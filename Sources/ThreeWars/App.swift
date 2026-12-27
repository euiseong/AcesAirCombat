import AppKit
import MetalKit
import SkyCore
import SkySound

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var window: NSWindow?
    private var host: GameHost?

    func applicationDidFinishLaunching(_ notification: Notification) {
        do {
            let host = try GameHost(options: options)
            NSApp.mainMenu = makeMenu()
            host.onLanguage = { [weak self] in NSApp.mainMenu = self?.makeMenu() }
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 1280, height: 800),
                styleMask: [.titled, .closable, .miniaturizable, .resizable],
                backing: .buffered, defer: false
            )
            window.title = gameTitle
            window.contentView = host.view
            window.contentMinSize = NSSize(width: 1_080, height: 680)
            window.collectionBehavior = .fullScreenPrimary
            window.isReleasedWhenClosed = false
            window.delegate = host
            window.center()
            window.makeKeyAndOrderFront(nil)
            window.makeFirstResponder(host.view)
            self.host = host
            self.window = window
            NSApp.activate()
        } catch {
            let alert = NSAlert()
            alert.messageText = tr("게임을 시작할 수 없습니다", "The game cannot start")
            alert.informativeText = tr("그래픽 장치를 준비하지 못했습니다: \(error)", "The graphics device could not be set up: \(error)")
            alert.runModal()
            NSApp.terminate(nil)
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    private func makeMenu() -> NSMenu {
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: tr("\(gameTitle) 종료", "Quit \(gameTitle)"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let windowMenu = NSMenu(title: tr("윈도우", "Window"))
        let fullScreen = windowMenu.addItem(
            withTitle: tr("전체 화면", "Full Screen"), action: #selector(NSWindow.toggleFullScreen(_:)), keyEquivalent: "f"
        )
        fullScreen.keyEquivalentModifierMask = [.command, .control]

        let main = NSMenu()
        for menu in [appMenu, windowMenu] {
            let item = NSMenuItem(title: menu.title, action: nil, keyEquivalent: "")
            item.submenu = menu
            main.addItem(item)
        }
        return main
    }
}

/// Passes raw key codes and mouse places on, and swallows them, so the system does not beep.
final class GameView: MTKView {
    var onKey: ((UInt16, Bool) -> Void)?
    var onPoint: ((SIMD2<Float>) -> Void)?
    var onButton: ((SIMD2<Float>, Bool) -> Void)?
    var onRightButton: ((Bool) -> Void)?

    override var acceptsFirstResponder: Bool { true }

    override func keyDown(with event: NSEvent) {
        if event.modifierFlags.contains(.command) {
            super.keyDown(with: event)
        } else if !event.isARepeat {
            onKey?(event.keyCode, true)
        }
    }

    override func keyUp(with event: NSEvent) { onKey?(event.keyCode, false) }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .activeInKeyWindow, .inVisibleRect], owner: self))
    }

    override func mouseMoved(with event: NSEvent) { onPoint?(place(of: event)) }
    override func mouseDragged(with event: NSEvent) { onPoint?(place(of: event)) }
    override func mouseDown(with event: NSEvent) { onButton?(place(of: event), true) }
    override func mouseUp(with event: NSEvent) { onButton?(place(of: event), false) }
    override func rightMouseDragged(with event: NSEvent) { onPoint?(place(of: event)) }
    override func rightMouseDown(with event: NSEvent) { onRightButton?(true) }
    override func rightMouseUp(with event: NSEvent) { onRightButton?(false) }

    /// Points from the top left, as the menus are drawn.
    private func place(of event: NSEvent) -> SIMD2<Float> {
        let point = convert(event.locationInWindow, from: nil)
        return SIMD2(Float(point.x), Float(bounds.height - point.y))
    }
}

@MainActor
final class GameHost: NSObject, MTKViewDelegate, NSWindowDelegate {
    let view: GameView
    private let renderer: Renderer
    private var game: Game
    private var lastFrame: CFTimeInterval?
    private var loadingFramesShown = 0
    private var language: Language
    /// The player has chosen another language, and the menu bar needs it too.
    var onLanguage: (() -> Void)?

    init(options: LaunchOptions) throws {
        renderer = try Renderer()
        let sound = SoundSystem()
        sound.isMuted = options.isMuted
        sound.start()   // without an audio device the game goes on in silence
        game = Game(options: options, logbook: .ofPlayer(), sound: sound)
        language = Language.current
        view = GameView(frame: NSRect(x: 0, y: 0, width: 1280, height: 800), device: renderer.device)
        super.init()
        view.colorPixelFormat = Renderer.colorFormat
        view.depthStencilPixelFormat = Renderer.depthFormat
        view.sampleCount = Renderer.sampleCount
        view.clearDepth = 0
        view.delegate = self
        view.onKey = { [weak self] code, down in
            if down { self?.game.press(code) } else { self?.game.release(code) }
        }
        view.onPoint = { [weak self] place in
            guard let self else { return }
            self.game.point(at: place)
            let size = self.view.bounds.size
            self.game.steer(SIMD2(Double(place.x) - size.width / 2, Double(place.y) - size.height / 2) / (size.height / 3))
        }
        view.onButton = { [weak self] place, isDown in
            self?.game.trigger(isDown)
            if isDown { self?.game.click(at: place) }
        }
        view.onRightButton = { [weak self] isDown in self?.game.look(isDown) }
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        if game.wantsToQuit { return NSApp.terminate(nil) }
        let now = CACurrentMediaTime()
        game.advance(realTime: now - (lastFrame ?? now))
        lastFrame = now
        if language != Language.current {
            language = Language.current
            onLanguage?()
        }

        guard let pass = view.currentRenderPassDescriptor, let drawable = view.currentDrawable,
              let buffer = renderer.queue.makeCommandBuffer() else { return }
        let size = view.drawableSize
        let canvas = SIMD2(Float(view.bounds.width), Float(view.bounds.height))
        let aspect = size.width / max(size.height, 1)
        if game.isLoading, loadingFramesShown >= 3, let flight = game.flightFrame(canvas: canvas) {
            // The words are on screen by now, so this may take a second.
            renderer.finishLoading(flight, aspect: aspect, aircraft: game.session?.sortie.player.spec.id)
            game.finishedLoading()
            lastFrame = nil
        }
        loadingFramesShown = game.isLoading ? loadingFramesShown + 1 : 0
        let frame = game.isLoading ? game.loadingFrame(canvas: canvas) : game.frame(canvas: canvas)
        renderer.draw(frame, aspect: aspect, pass: pass, in: buffer)
        buffer.present(drawable)
        buffer.commit()
    }

    func windowDidResignKey(_ notification: Notification) { game.loseFocus() }
    func windowDidBecomeKey(_ notification: Notification) { game.gainFocus() }
}
