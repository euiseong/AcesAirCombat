import SkyCore

/// Names shown to the player.
extension Era {
    var title: String {
        switch self {
        case .ww2: return "제2차 세계대전"
        case .korea: return "한국전쟁"
        case .vietnam: return "베트남전쟁"
        }
    }

    var years: String {
        switch self {
        case .ww2: return "1944–1945"
        case .korea: return "1950–1953"
        case .vietnam: return "1965–1972"
        }
    }

    var summary: String {
        switch self {
        case .ww2: return "유럽과 태평양. 프로펠러와 기관총, 고도와 속도의 싸움."
        case .korea: return "압록강 위의 첫 제트기 전쟁. 프로펠러기도 아직 날고 있다."
        case .vietnam: return "음속의 전투기와 초기 미사일. 그래도 마지막은 선회전."
        }
    }

    func name(of side: Side) -> String {
        switch (self, side) {
        case (_, .unitedStates): return "미국"
        case (.ww2, _): return "독일 · 일본"
        case (.korea, _): return "북한 · 중국 · 소련"
        case (.vietnam, _): return "북베트남"
        }
    }

    func summary(of side: Side) -> String {
        switch (self, side) {
        case (.ww2, .unitedStates): return "폭격기를 지키고 함대를 엄호한다. 수에서 앞서지만 멀리 날아가야 한다."
        case (.ww2, .opponent): return "줄어드는 연료와 조종사로 자기 하늘을 막는다."
        case (.korea, .unitedStates): return "먼 기지에서 날아와 짧은 시간만 머문다. 조종성이 좋은 기체를 쓴다."
        case (.korea, .opponent): return "강 건너에서 고도를 잡고 내려온다. 빠르게 오르고 무겁게 때린다."
        case (.vietnam, .unitedStates): return "강한 추력과 미사일. 지대공 미사일과 매복을 뚫어야 한다."
        case (.vietnam, .opponent): return "지상 관제를 받아 작고 날렵한 기체로 기습한다."
        }
    }
}

extension Theater {
    var title: String {
        switch self {
        case .europe: return "유럽 전선"
        case .pacific: return "태평양 전선"
        case .korea: return "한반도"
        case .vietnam: return "베트남"
        }
    }
}

extension AircraftSpec {
    var character: String {
        switch id {
        case "p51d": return "멀리, 빠르게 나는 호위 전투기. 높은 고도에서 강하다."
        case "p47d": return "무겁고 튼튼하다. 급강하와 여덟 정의 기관총이 무기다."
        case "bf109g": return "가볍고 잘 오른다. 빠르게 날면 조종간이 굳는다."
        case "fw190d9": return "횡전이 빠르다. 물-메탄올을 쓰면 잠시 더 빨라진다."
        case "f6f5": return "튼튼하고 다루기 쉽다. 제로보다 빠르다."
        case "f4u1d": return "낮은 고도에서 빠르다. 느리게 날 때는 까다롭다."
        case "a6m5": return "가장 작게 돈다. 그러나 맞으면 쉽게 불붙는다."
        case "ki84": return "속도와 선회의 균형이 좋다. 승강타는 무겁다."
        case "f86f": return "음속 가까이에서도 조종이 살아 있다."
        case "f80c": return "곧은 날개의 1세대 제트기. 안정적이지만 느리다."
        case "f9f2": return "항공모함의 제트기. 20mm 기관포 네 문을 싣는다."
        case "mig15bis": return "잘 오르고 한 방이 무겁다. 빠르게 날면 승강타가 굳는다."
        case "la11": return "마지막 세대의 프로펠러 전투기. 23mm 기관포 세 문."
        case "yak9p": return "가볍고 날렵하다. 20mm 기관포 세 문을 싣는다."
        case "f4e": return "큰 추력과 미사일 여덟 발, 그리고 기관포."
        case "f8e": return "기관포 네 문과 사이드와인더. 실속 부근이 거칠다."
        case "f105d": return "낮은 고도에서 빠르다. 선회전은 피해야 한다."
        case "mig17f": return "느린 선회전의 강자. 기관포만 싣는다."
        case "mig19": return "추력이 넉넉하고 30mm 기관포가 세 문이다."
        case "mig21": return "작고 빠르다. 급하게 돌면 속도를 금방 잃는다."
        default: return ""
        }
    }

    var armament: String {
        var parts = guns.map { "\($0.name) ×\($0.count)" }
        parts += missiles.map { "\($0.missile.name) ×\($0.count)" }
        return parts.joined(separator: "  ·  ")
    }
}

extension Skill {
    var title: String {
        switch self {
        case .novice: return "신참"
        case .regular: return "보통"
        case .veteran: return "숙련"
        case .ace: return "에이스"
        }
    }
}

extension Goal {
    func text(in mission: Mission) -> String {
        func name(_ id: String) -> String { mission.flights.first { $0.id == id }?.callsign ?? "" }
        func total(_ ids: [String]) -> Int { mission.flights.filter { ids.contains($0.id) }.reduce(0) { $0 + $1.count } }
        switch self {
        case .shootDown(let ids, let count): return "\(name(ids.first ?? "")) \(total(ids))대 가운데 \(count)대 격추"
        case .protect(let id, let count): return "\(name(id)) \(total([id]))대 가운데 \(count)대 이상 통과"
        case .stop(let id, let count): return "\(name(id)) \(total([id]))대 가운데 \(count)대까지만 통과 허용"
        case .reach: return "귀환 지점 도달"
        }
    }
}
