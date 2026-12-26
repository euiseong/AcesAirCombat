import Foundation

/// Where the maps are: inside the application, or in the project when the game is run from the build folder.
public enum MapFolder {
    public static let url: URL? = {
        var places = [Bundle.main.resourceURL].compactMap { $0?.appendingPathComponent("Maps") }
        var folder = URL(fileURLWithPath: CommandLine.arguments[0]).resolvingSymlinksInPath().deletingLastPathComponent()
        for _ in 0..<5 {
            places.append(folder.appendingPathComponent("Resources/Maps"))
            folder.deleteLastPathComponent()
        }
        places.append(URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("Resources/Maps"))
        return places.first { folder in Region.allCases.contains { FileManager.default.fileExists(atPath: file($0, in: folder).path) } }
    }()

    /// Regions whose map is not there, which only happens when the application has been taken apart.
    public static var missing: [Region] {
        guard let url else { return Region.allCases }
        return Region.allCases.filter { !FileManager.default.fileExists(atPath: file($0, in: url).path) }
    }

    static func file(_ region: Region, in folder: URL) -> URL { folder.appendingPathComponent("\(region.rawValue).map") }

    static func ground(of region: Region) -> Ground {
        guard let url else { fatalError("The maps are missing: there is no folder Resources/Maps.") }
        do {
            return Ground(try GroundMap(contentsOf: file(region, in: url)))
        } catch {
            fatalError("The map of \(region.rawValue) cannot be read: \(error)")
        }
    }
}
