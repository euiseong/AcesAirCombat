/// Every cockpit there is. Each group of aircraft has its own table in a file of its own.
enum Cockpits {
    struct Recipe {
        var lettering: Lettering
        var build: (inout CockpitBuilder) -> Void
    }

    private static let all = [unitedStates, axis, korea, vietnam, soviet].reduce(into: [:]) { $0.merge($1) { a, _ in a } }

    static func has(_ id: String) -> Bool { all[id] != nil }

    static func build(_ id: String) -> CockpitBuilder? {
        guard let recipe = all[id] else { return nil }
        var builder = CockpitBuilder(recipe.lettering)
        recipe.build(&builder)
        for mirror in CockpitMirror.hung(in: id) { builder.mirror(mirror, from: Float3(Posture.of(id).shift)) }
        builder.finish()
        return builder
    }
}
