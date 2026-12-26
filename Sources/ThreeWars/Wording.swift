import SkyCore

/// The same in every language.
let gameTitle = "Ace's Air Combat"

var arcadeWord: String { tr("아케이드", "Arcade") }

/// What the player is told about the maps. The notices are in the words that the owners of the measurements ask for;
/// Resources/Maps/SOURCES.md has them in full.
enum MapCredits {
    static var title: String { tr("지형 자료", "The maps") }
    static var summary: String {
        tr("실제 지형 측정 자료를 줄이고 고쳐 만들었습니다. 전쟁 뒤에 생긴 저수지, 매립지, 시가지는 어림잡아 걷어 냈습니다. 길은 게임에서 그린 것이고, 이름에 '가상'이 붙은 기지는 실제로는 없던 곳입니다.",
           "The country is real: measurements of it, reduced and changed. Reservoirs, filled land and suburbs newer than the wars have been taken away by estimate. The roads are drawn for the game, and a base called fictional never existed.")
    }
    static let notices = [
        "Heights and water: produced using Copernicus WorldDEM-90 © DLR e.V. 2010-2014 and © Airbus Defence and Space GmbH 2014-2018 provided under COPERNICUS by the European Union and ESA; all rights reserved.",
        "The organisations in charge of the Copernicus programme by law or by delegation do not incur any liability for any use of the Copernicus WorldDEM-90.",
        "Woods, fields and towns: © ESA WorldCover project / Contains modified Copernicus Sentinel data (2021) processed by ESA WorldCover consortium. ESA WorldCover 10 m 2021 v200, CC BY 4.0, changed.",
    ]
}

/// Names shown to the player.
extension Era {
    var title: String {
        switch self {
        case .ww2: return tr("제2차 세계대전", "World War II")
        case .korea: return tr("한국전쟁", "Korean War")
        case .vietnam: return tr("베트남전쟁", "Vietnam War")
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
        case .ww2: return tr("유럽과 태평양. 프로펠러와 기관총, 고도와 속도의 싸움.", "Europe and the Pacific. Propellers and machine guns, a contest of height and speed.")
        case .korea: return tr("압록강 위의 첫 제트기 전쟁. 프로펠러기도 아직 날고 있다.", "The first jet war, above the Yalu. Propeller fighters are still flying too.")
        case .vietnam: return tr("음속의 전투기와 초기 미사일. 그래도 마지막은 선회전.", "Supersonic fighters and early missiles. In the end it still comes down to a turning fight.")
        }
    }

    func name(of side: Side) -> String {
        switch (self, side) {
        case (_, .unitedStates): return tr("미국", "United States")
        case (.ww2, _): return tr("독일 · 일본", "Germany · Japan")
        case (.korea, _): return tr("북한 · 중국 · 소련", "North Korea · China · USSR")
        case (.vietnam, _): return tr("북베트남", "North Vietnam")
        }
    }

    func summary(of side: Side) -> String {
        switch (self, side) {
        case (.ww2, .unitedStates): return tr("폭격기를 지키고 함대를 엄호한다. 수에서 앞서지만 멀리 날아가야 한다.", "Guard the bombers and cover the fleet. You have the numbers, but a long way to fly.")
        case (.ww2, .opponent): return tr("줄어드는 연료와 조종사로 자기 하늘을 막는다.", "Defend your own sky while fuel and pilots run out.")
        case (.korea, .unitedStates): return tr("먼 기지에서 날아와 짧은 시간만 머문다. 조종성이 좋은 기체를 쓴다.", "Fly in from distant bases and stay only a short while. Your aircraft handle well.")
        case (.korea, .opponent): return tr("강 건너에서 고도를 잡고 내려온다. 빠르게 오르고 무겁게 때린다.", "Gain height beyond the river, then come down. You climb fast and hit hard.")
        case (.vietnam, .unitedStates): return tr("강한 추력과 미사일. 지대공 미사일과 매복을 뚫어야 한다.", "Powerful engines and missiles. Get past the SAMs and the ambushes.")
        case (.vietnam, .opponent): return tr("지상 관제를 받아 작고 날렵한 기체로 기습한다.", "Small, nimble aircraft, guided from the ground to strike by surprise.")
        }
    }
}

extension Theater {
    var title: String {
        switch self {
        case .europe: return tr("유럽 전선", "Europe")
        case .pacific: return tr("태평양 전선", "Pacific")
        case .korea: return tr("한반도", "Korea")
        case .vietnam: return tr("베트남", "Vietnam")
        }
    }
}

extension AircraftSpec {
    var character: String {
        switch id {
        case "p51d": return tr("멀리, 빠르게 나는 호위 전투기. 높은 고도에서 강하다.", "An escort fighter that flies far and fast. Strong at high altitude.")
        case "p47d": return tr("무겁고 튼튼하다. 급강하와 여덟 정의 기관총이 무기다.", "Heavy and tough. Its weapons are the dive and eight machine guns.")
        case "bf109g": return tr("가볍고 잘 오른다. 빠르게 날면 조종간이 굳는다.", "Light, and climbs well. At high speed the stick grows stiff.")
        case "fw190d9": return tr("횡전이 빠르다. 물-메탄올을 쓰면 잠시 더 빨라진다.", "Rolls fast. Water-methanol makes it faster still for a while.")
        case "f6f5": return tr("튼튼하고 다루기 쉽다. 제로보다 빠르다.", "Tough and easy to handle. Faster than the Zero.")
        case "f4u1d": return tr("낮은 고도에서 빠르다. 느리게 날 때는 까다롭다.", "Fast at low altitude. Tricky when flown slowly.")
        case "a6m5": return tr("가장 작게 돈다. 그러나 맞으면 쉽게 불붙는다.", "Turns tighter than anything else, but catches fire easily when hit.")
        case "ki84": return tr("속도와 선회의 균형이 좋다. 승강타는 무겁다.", "A good balance of speed and turn. The elevator is heavy.")
        case "f86f": return tr("음속 가까이에서도 조종이 살아 있다.", "Still answers the controls close to the speed of sound.")
        case "f80c": return tr("곧은 날개의 1세대 제트기. 안정적이지만 느리다.", "A first-generation jet with straight wings. Steady but slow.")
        case "f9f2": return tr("항공모함의 제트기. 20mm 기관포 네 문을 싣는다.", "A carrier jet with four 20 mm cannon.")
        case "mig15bis": return tr("잘 오르고 한 방이 무겁다. 빠르게 날면 승강타가 굳는다.", "Climbs well and hits hard. At high speed the elevator grows stiff.")
        case "la11": return tr("마지막 세대의 프로펠러 전투기. 23mm 기관포 세 문.", "One of the last propeller fighters. Three 23 mm cannon.")
        case "yak9p": return tr("가볍고 날렵하다. 20mm 기관포 세 문을 싣는다.", "Light and nimble. Carries three 20 mm cannon.")
        case "f4e": return tr("큰 추력과 미사일 여덟 발, 그리고 기관포.", "Great power, eight missiles, and a gun.")
        case "f8e": return tr("기관포 네 문과 사이드와인더. 실속 부근이 거칠다.", "Four cannon and Sidewinders. Rough near the stall.")
        case "f105d": return tr("낮은 고도에서 빠르다. 선회전은 피해야 한다.", "Fast at low altitude. Stay out of turning fights.")
        case "mig17f": return tr("느린 선회전의 강자. 기관포만 싣는다.", "A master of the slow turning fight. Carries only cannon.")
        case "mig19": return tr("추력이 넉넉하고 30mm 기관포가 세 문이다.", "Power to spare and three 30 mm cannon.")
        case "mig21": return tr("작고 빠르다. 급하게 돌면 속도를 금방 잃는다.", "Small and fast. Hard turns quickly cost it its speed.")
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
        case .novice: return tr("신참", "Novice")
        case .regular: return tr("보통", "Regular")
        case .veteran: return tr("숙련", "Veteran")
        case .ace: return tr("에이스", "Ace")
        }
    }
}

extension Goal {
    func text(in mission: Mission) -> String {
        func name(_ id: String) -> String { mission.flights.first { $0.id == id }?.callsign ?? "" }
        /// "bombers", or "aircraft" for flights with different names.
        func group(_ ids: [String]) -> String {
            let names = Set(ids.map(name))
            return names.count == 1 ? names.first!.lowercased() + "s" : "aircraft"
        }
        func total(_ ids: [String]) -> Int { mission.flights.filter { ids.contains($0.id) }.reduce(0) { $0 + $1.count } }
        switch self {
        case .shootDown(let ids, let count):
            return tr("\(name(ids.first ?? "")) \(total(ids))대 가운데 \(count)대 격추",
                      count == total(ids) ? "Shoot down all \(count) \(group(ids))" : "Shoot down \(count) of \(total(ids)) \(group(ids))")
        case .protect(let id, let count):
            return tr("\(name(id)) \(total([id]))대 가운데 \(count)대 이상 통과", "Get at least \(count) of \(total([id])) \(group([id])) through")
        case .stop(let id, let count):
            return tr("\(name(id)) \(total([id]))대 가운데 \(count)대까지만 통과 허용", "Let no more than \(count) of \(total([id])) \(group([id])) through")
        case .reach: return tr("귀환 지점 도달", "Reach the return point")
        }
    }
}
