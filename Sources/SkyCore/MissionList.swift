/// Invented sorties set in real campaigns. No real pilot, unit victory or loss is re-enacted.
public extension Mission {
    static let all: [Mission] =
        europeAmerican + europeGerman + pacificAmerican + pacificJapanese
        + koreaAmerican + koreaCommunist + vietnamAmerican + vietnamNorth
}

private func flight(
    _ id: String, _ callsign: String, _ aircraft: String?, _ side: Side, count: Int,
    from start: Waypoint, heading: Double, _ duty: Duty, _ skill: Skill = .regular, after arrival: Double = 0
) -> Flight {
    Flight(id: id, callsign: callsign, aircraft: aircraft, side: side, count: count,
           start: start, heading: heading, duty: duty, skill: skill, arrival: arrival)
}

/// The player's own flight of four.
private func lead(_ callsign: String, _ side: Side, from start: Waypoint, heading: Double, count: Int = 4) -> Flight {
    flight("lead", callsign, nil, side, count: count, from: start, heading: heading, .followPlayer, .veteran)
}

// MARK: Europe

private let europeAmerican = [
    Mission(
        id: "europe-us-1", theater: .europe, side: .unitedStates,
        title: "베를린으로 가는 길", date: "1944년 3월", place: "독일 북부 평원",
        background: "미 제8공군이 베를린을 한낮에 폭격하기 시작했습니다. 전투기들이 구간을 나누어 폭격기를 끝까지 호위합니다.",
        orders: "B-17 편대가 표적 구역을 통과할 때까지 지키십시오. Bf 109 두 개 편대가 차례로 올라오고 있습니다. 폭격기에서 멀리 떨어지지 마십시오.",
        hour: 13,
        goals: [.protect("bombers", atLeast: 4)],
        flights: [
            lead("머스터드", .unitedStates, from: Waypoint(-2, 8, 7_600), heading: 90),
            flight("bombers", "폭격기", "b17g", .unitedStates, count: 6, from: Waypoint(0, 6, 7_000), heading: 90,
                   .route([Waypoint(45, 6, 7_000)], speed: 103)),
            flight("bandits1", "적기", "bf109g", .opponent, count: 4, from: Waypoint(24, -8, 8_000), heading: 250, .attack("bombers")),
            flight("bandits2", "적기", "bf109g", .opponent, count: 2, from: Waypoint(42, 20, 7_800), heading: 290, .attack("bombers"), after: 130),
        ],
        sites: []
    ),
    Mission(
        id: "europe-us-2", theater: .europe, side: .unitedStates,
        title: "교두보 위의 우산", date: "1944년 6월", place: "노르망디 해안",
        background: "상륙한 병력과 보급선 위를 연합군 전투기가 새벽부터 밤까지 교대로 덮고 있습니다.",
        orders: "해안을 향해 낮게 들어오는 Bf 109 편대를 막으십시오. 낮은 고도에서는 속도를 잃으면 되찾기 어렵습니다.",
        hour: 8,
        goals: [.shootDown(["bandits1", "bandits2"], count: 4)],
        flights: [
            lead("코럴", .unitedStates, from: Waypoint(0, 0, 2_200), heading: 150),
            flight("bandits1", "적기", "bf109g", .opponent, count: 4, from: Waypoint(6, 15, 900), heading: 330, .hunt),
            flight("bandits2", "적기", "bf109g", .opponent, count: 2, from: Waypoint(-14, 14, 1_500), heading: 40, .hunt, .veteran, after: 90),
        ],
        sites: []
    ),
    Mission(
        id: "europe-us-3", theater: .europe, side: .unitedStates,
        title: "눈 덮인 숲", date: "1944년 12월", place: "아르덴",
        background: "짙은 안개가 일주일 넘게 두 나라 공군을 묶어 두었습니다. 날이 개자 양쪽 모두 한꺼번에 떠올랐습니다.",
        orders: "전선 상공의 적 전투기를 몰아내십시오. 새로 배치된 Fw 190D-9가 섞여 있습니다. 높은 속도에서도 잘 도는 상대이니 고도의 이점을 지키십시오.",
        hour: 11,
        goals: [.shootDown(["bandits1", "bandits2"], count: 4)],
        flights: [
            lead("올리브", .unitedStates, from: Waypoint(-6, 6, 4_500), heading: 60),
            flight("bandits1", "적기", "bf109g", .opponent, count: 4, from: Waypoint(9, -3, 4_000), heading: 240, .hunt),
            flight("bandits2", "적기", "fw190d9", .opponent, count: 3, from: Waypoint(18, 8, 5_200), heading: 280, .hunt, .veteran, after: 60),
        ],
        sites: []
    ),
]

private let europeGerman = [
    Mission(
        id: "europe-de-1", theater: .europe, side: .opponent,
        title: "폭격기 요격", date: "1944년 5월", place: "독일 중부",
        background: "연합군 폭격기가 합성 연료 공장을 노리기 시작했습니다. 연료가 끊기면 전투기도 뜰 수 없습니다.",
        orders: "B-17을 두 대 이상 떨어뜨리십시오. 기총좌가 사방을 향하고 있으니 뒤에서 천천히 다가가지 말고, 옆이나 앞에서 빠르게 스쳐 지나가십시오.",
        hour: 12,
        goals: [.shootDown(["bombers"], count: 2)],
        flights: [
            lead("코르모란", .opponent, from: Waypoint(16, -4, 8_000), heading: 250),
            flight("bombers", "폭격기", "b17g", .unitedStates, count: 5, from: Waypoint(0, 0, 7_000), heading: 90,
                   .route([Waypoint(48, 0, 7_000)], speed: 103)),
            flight("escort", "호위기", "p51d", .unitedStates, count: 3, from: Waypoint(-3, 2, 7_900), heading: 90, .escort("bombers")),
        ],
        sites: []
    ),
    Mission(
        id: "europe-de-2", theater: .europe, side: .opponent,
        title: "공장 위의 전투", date: "1944년 9월", place: "독일 서부",
        background: "호위 전투기들이 폭격기 곁을 떠나 앞서 나가며 독일 전투기를 찾아다닙니다. 어디서나 먼저 발견하는 쪽이 유리합니다.",
        orders: "낮게 훑고 지나가는 P-47 편대를 막으십시오. P-47은 강하에서 따라갈 수 없으니 급강하로 끌려 내려가지 마십시오.",
        hour: 15,
        goals: [.shootDown(["raiders"], count: 3)],
        flights: [
            lead("팔케", .opponent, from: Waypoint(3, -8, 3_500), heading: 200),
            flight("raiders", "적기", "p47d", .unitedStates, count: 4, from: Waypoint(-3, 8, 2_300), heading: 20, .hunt),
        ],
        sites: []
    ),
    Mission(
        id: "europe-de-3", theater: .europe, side: .opponent,
        title: "돌아가는 길", date: "1945년 1월 1일", place: "네덜란드 국경",
        background: "약 천 대가 새벽의 연합군 비행장을 기습했지만, 돌아오는 길에 많은 조종사를 잃었습니다.",
        orders: "살아서 돌아가는 것이 임무입니다. 동쪽의 귀환 지점까지 가십시오. P-51 초계 편대와 P-47이 길목을 지키고 있습니다.",
        hour: 9.5,
        goals: [.reach(Waypoint(48, -4, 0), within: 4_000)],
        flights: [
            lead("하비히트", .opponent, from: Waypoint(-4, 2, 500), heading: 85, count: 3),
            flight("patrol1", "적기", "p51d", .unitedStates, count: 2, from: Waypoint(16, -8, 2_500), heading: 200, .hunt),
            flight("patrol2", "적기", "p47d", .unitedStates, count: 3, from: Waypoint(36, 12, 2_800), heading: 320, .hunt, after: 45),
        ],
        sites: [GroundSite(kind: .lightGuns, east: 8, south: 0, side: .unitedStates)]
    ),
]

// MARK: The Pacific

private let pacificAmerican = [
    Mission(
        id: "pacific-us-1", theater: .pacific, side: .unitedStates,
        title: "라바울 상공", date: "1944년 1월", place: "뉴브리튼섬",
        background: "솔로몬 제도의 새 비행장에서 출격한 전투기들이 라바울의 일본 항공대를 날마다 끌어냅니다.",
        orders: "제로기 여섯 대가 섬 위로 올라오고 있습니다. 시속 320km 아래에서 함께 돌면 이길 수 없습니다. 위에서 덮치고 그대로 빠져나가십시오.",
        hour: 10,
        goals: [.shootDown(["zeros1", "zeros2"], count: 3)],
        flights: [
            lead("아이언", .unitedStates, from: Waypoint(-8, 8, 6_200), heading: 45),
            flight("zeros1", "적기", "a6m5", .opponent, count: 4, from: Waypoint(4, -4, 3_800), heading: 225, .hunt, .novice),
            flight("zeros2", "적기", "a6m5", .opponent, count: 2, from: Waypoint(10, 4, 4_800), heading: 270, .hunt, after: 60),
        ],
        sites: []
    ),
    Mission(
        id: "pacific-us-2", theater: .pacific, side: .unitedStates,
        title: "함대를 향한 공습대", date: "1944년 6월 19일", place: "마리아나 서쪽 바다",
        background: "필리핀해 해전 첫날, 레이더가 240km 밖에서 공습대를 잡았습니다. 적은 6,000m 부근에서 대형을 다시 짜느라 귀중한 시간을 보냈습니다.",
        orders: "공습대가 함대에 닿기 전에 막으십시오. 두 대 넘게 통과하면 실패입니다. 호위기보다 공습대를 먼저 노리십시오.",
        hour: 10.6,
        goals: [.stop("raid", atMost: 2)],
        flights: [
            lead("바이퍼", .unitedStates, from: Waypoint(10, 0, 7_000), heading: 270),
            flight("raid", "공습대", "a6m5", .opponent, count: 6, from: Waypoint(-10, 0, 5_800), heading: 90,
                   .route([Waypoint(38, 0, 5_000)], speed: 105)),
            flight("cover", "호위기", "a6m5", .opponent, count: 3, from: Waypoint(-11, -1, 6_600), heading: 90, .escort("raid"), .novice),
        ],
        sites: []
    ),
    Mission(
        id: "pacific-us-3", theater: .pacific, side: .unitedStates,
        title: "초계선 15번", date: "1945년 4월", place: "오키나와 북쪽",
        background: "오키나와를 둘러싼 레이더 초계함들이 날마다 몰려오는 공격기를 가장 먼저 마주합니다.",
        orders: "초계함을 향해 낮게 들어오는 두 무리를 막으십시오. 모두 합쳐 여섯 대를 떨어뜨려야 합니다. 두 번째 무리에는 빠른 Ki-84가 있습니다.",
        hour: 16,
        goals: [.shootDown(["low", "high"], count: 6)],
        flights: [
            lead("델타", .unitedStates, from: Waypoint(0, 6, 3_000), heading: 0),
            flight("low", "적기", "a6m5", .opponent, count: 5, from: Waypoint(2, -12, 800), heading: 180,
                   .route([Waypoint(1, 34, 600)], speed: 100), .novice),
            flight("high", "적기", "ki84", .opponent, count: 3, from: Waypoint(-12, -12, 3_600), heading: 140, .hunt, after: 60),
        ],
        sites: []
    ),
]

private let pacificJapanese = [
    Mission(
        id: "pacific-jp-1", theater: .pacific, side: .opponent,
        title: "화산섬 방어", date: "1944년 1월", place: "라바울",
        background: "라바울의 전투기는 매일 줄어들고, 보충되는 조종사는 갈수록 어려집니다.",
        orders: "F4U 편대가 높은 곳에서 덮쳐 올 것입니다. 첫 공격을 급선회로 피하고, 속도를 잃은 상대를 선회전으로 끌어들이십시오. 두 대를 떨어뜨리면 됩니다.",
        hour: 9,
        goals: [.shootDown(["corsairs"], count: 2)],
        flights: [
            lead("하야부사", .opponent, from: Waypoint(6, 0, 4_600), heading: 230, count: 4),
            flight("corsairs", "적기", "f4u1d", .unitedStates, count: 4, from: Waypoint(-8, 9, 5_600), heading: 50, .hunt),
        ],
        sites: []
    ),
    Mission(
        id: "pacific-jp-2", theater: .pacific, side: .opponent,
        title: "레이테로 가는 폭격기", date: "1944년 11월", place: "필리핀 레이테섬",
        background: "미군이 레이테에 상륙한 뒤, 일본은 필리핀에 남은 항공 전력을 모두 쏟아붓고 있습니다.",
        orders: "G4M 폭격기 세 대를 호위하십시오. 두 대 이상이 목표까지 가야 합니다. G4M은 불이 쉽게 붙으니 적이 사격 위치에 들기 전에 막아야 합니다.",
        hour: 7,
        goals: [.protect("bombers", atLeast: 2)],
        flights: [
            lead("키쿠", .opponent, from: Waypoint(-3, 0, 4_600), heading: 90),
            flight("bombers", "폭격기", "g4m", .opponent, count: 3, from: Waypoint(0, 0, 4_000), heading: 90,
                   .route([Waypoint(38, 0, 4_000)], speed: 95)),
            flight("hellcats", "적기", "f6f5", .unitedStates, count: 2, from: Waypoint(24, -10, 4_800), heading: 240, .attack("bombers")),
            flight("late", "적기", "f6f5", .unitedStates, count: 2, from: Waypoint(40, 12, 5_000), heading: 290, .attack("bombers"), .novice, after: 120),
        ],
        sites: []
    ),
    Mission(
        id: "pacific-jp-3", theater: .pacific, side: .opponent,
        title: "본토 상공", date: "1945년 2월", place: "간토 앞바다",
        background: "미 항공모함이 처음으로 도쿄 부근 비행장들을 직접 공격했습니다.",
        orders: "해안을 넘어오는 F6F 전투기 소탕대를 막으십시오. 두 편대가 시간 차를 두고 옵니다. 세 대를 떨어뜨리십시오.",
        hour: 8,
        goals: [.shootDown(["sweep1", "sweep2"], count: 3)],
        flights: [
            lead("츠바메", .opponent, from: Waypoint(0, -6, 5_200), heading: 150),
            flight("sweep1", "적기", "f6f5", .unitedStates, count: 4, from: Waypoint(6, 9, 4_600), heading: 330, .hunt),
            flight("sweep2", "적기", "f6f5", .unitedStates, count: 2, from: Waypoint(-10, 14, 5_400), heading: 20, .hunt, .veteran, after: 75),
        ],
        sites: []
    ),
]

// MARK: Korea

private let koreaAmerican = [
    Mission(
        id: "korea-us-1", theater: .korea, side: .unitedStates,
        title: "압록강 초계", date: "1952년 9월", place: "평안북도 상공",
        background: "전투기들은 김포와 수원에서 320km를 날아와 20분 남짓만 머물 수 있습니다. 미그는 강 건너에서 고도를 잡고 내려옵니다.",
        orders: "미그 여섯 대가 남쪽으로 내려오고 있습니다. 두 대를 떨어뜨리십시오. 9,000m 위에서는 미그가 유리하니 싸움을 아래로 끌고 내려오십시오.",
        hour: 14,
        goals: [.shootDown(["migs1", "migs2"], count: 2)],
        flights: [
            lead("재규어", .unitedStates, from: Waypoint(-4, 14, 9_800), heading: 20),
            flight("migs1", "적기", "mig15bis", .opponent, count: 4, from: Waypoint(6, -16, 9_000), heading: 200, .hunt, .novice),
            flight("migs2", "적기", "mig15bis", .opponent, count: 2, from: Waypoint(-20, -14, 10_200), heading: 130, .hunt, after: 60),
        ],
        sites: []
    ),
    Mission(
        id: "korea-us-2", theater: .korea, side: .unitedStates,
        title: "강변의 철교", date: "1951년 4월", place: "신의주",
        background: "B-29가 압록강 철교를 대낮에 공격합니다. 다리는 미그 기지에서 몇 분 거리입니다.",
        orders: "B-29 네 대 가운데 세 대 이상을 지켜 폭격 구간을 통과시키십시오. 미그의 37mm 포는 한 발로도 폭격기를 떨어뜨릴 수 있습니다.",
        hour: 11,
        goals: [.protect("bombers", atLeast: 3)],
        flights: [
            lead("인디고", .unitedStates, from: Waypoint(3, 6, 6_600), heading: 315),
            flight("bombers", "폭격기", "b29", .unitedStates, count: 4, from: Waypoint(0, 4, 5_200), heading: 315,
                   .route([Waypoint(-34, -30, 5_200)], speed: 140)),
            flight("migs1", "적기", "mig15bis", .opponent, count: 3, from: Waypoint(-20, -30, 7_500), heading: 150, .attack("bombers")),
            flight("migs2", "적기", "mig15bis", .opponent, count: 2, from: Waypoint(-44, -14, 8_000), heading: 100, .attack("bombers"), after: 90),
        ],
        sites: [GroundSite(kind: .heavyGuns, east: -27, south: -23, side: .opponent)]
    ),
    Mission(
        id: "korea-us-3", theater: .korea, side: .unitedStates,
        title: "서해의 섬", date: "1951년 11월", place: "대화도 부근",
        background: "압록강 어귀의 섬을 두고 양쪽이 다투고 있습니다. 프로펠러 전투기와 제트기가 한 하늘에서 마주치는 마지막 시기입니다.",
        orders: "섬으로 향하는 La-11 편대를 막고, 뒤따르는 미그를 상대하십시오. 모두 다섯 대입니다. La-11은 느리지만 작게 돕니다.",
        hour: 15.5,
        goals: [.shootDown(["las", "migs"], count: 5)],
        flights: [
            lead("시에라", .unitedStates, from: Waypoint(10, 12, 5_500), heading: 310),
            flight("las", "적기", "la11", .opponent, count: 4, from: Waypoint(-8, -4, 3_000), heading: 200,
                   .route([Waypoint(-20, 34, 2_500)], speed: 120)),
            flight("migs", "적기", "mig15bis", .opponent, count: 3, from: Waypoint(4, -24, 7_500), heading: 190, .hunt, after: 40),
        ],
        sites: []
    ),
]

private let koreaCommunist = [
    Mission(
        id: "korea-op-1", theater: .korea, side: .opponent,
        title: "전쟁의 첫 여름", date: "1950년 7월", place: "수원 북쪽",
        background: "개전 직후 북한 공군은 130여 대로 출발했지만, 일본에서 날아온 미군 제트기를 처음 마주했습니다.",
        orders: "F-80 두 대가 낮게 날며 지상 부대를 찾고, 다른 두 대가 뒤에서 따라옵니다. 합쳐서 두 대를 떨어뜨리십시오. 제트기를 뒤에서 쫓지 말고, 높은 곳에서 앞을 가로막으십시오.",
        hour: 12,
        goals: [.shootDown(["strike", "jets"], count: 2)],
        flights: [
            lead("백두", .opponent, from: Waypoint(0, -6, 3_000), heading: 180),
            flight("strike", "공격기", "f80c", .unitedStates, count: 2, from: Waypoint(-2, 9, 1_500), heading: 10,
                   .route([Waypoint(2, -14, 1_300), Waypoint(-8, -26, 1_300), Waypoint(-14, 30, 1_800)], speed: 135)),
            flight("jets", "적기", "f80c", .unitedStates, count: 2, from: Waypoint(-4, 20, 2_600), heading: 10, .hunt, .novice, after: 30),
        ],
        sites: []
    ),
    Mission(
        id: "korea-op-2", theater: .korea, side: .opponent,
        title: "남시의 폭격기", date: "1951년 10월", place: "평안북도 남시",
        background: "건설 중인 비행장을 노리고 B-29가 대낮에 올라왔습니다. 이 무렵의 손실로 미군은 주간 폭격을 그만두게 됩니다.",
        orders: "B-29를 두 대 떨어뜨리십시오. 세이버가 위에서 덮고 있습니다. 동료가 호위기를 붙드는 사이에 폭격기로 곧장 들어가십시오.",
        hour: 9.7,
        goals: [.shootDown(["bombers"], count: 2)],
        flights: [
            lead("랴오둥", .opponent, from: Waypoint(-14, -22, 8_800), heading: 140),
            flight("bombers", "폭격기", "b29", .unitedStates, count: 3, from: Waypoint(4, 4, 6_100), heading: 280,
                   .route([Waypoint(-52, -6, 6_100)], speed: 140)),
            flight("sabres", "호위기", "f86f", .unitedStates, count: 4, from: Waypoint(7, 6, 7_800), heading: 280, .escort("bombers")),
        ],
        sites: []
    ),
    Mission(
        id: "korea-op-3", theater: .korea, side: .opponent,
        title: "강 건너의 세이버", date: "1953년 5월", place: "미그 회랑",
        background: "휴전 협상이 막바지에 이르렀지만, 하늘의 싸움은 전쟁 중 가장 격렬합니다.",
        orders: "세이버 네 대가 강을 따라 초계 중입니다. 두 대를 떨어뜨리십시오. 불리하면 위로 올라가십시오. 세이버는 따라오지 못합니다.",
        hour: 17,
        goals: [.shootDown(["sabres"], count: 2)],
        flights: [
            lead("창장", .opponent, from: Waypoint(2, -16, 10_500), heading: 190),
            flight("sabres", "적기", "f86f", .unitedStates, count: 4, from: Waypoint(-2, 14, 9_500), heading: 10, .hunt, .veteran),
        ],
        sites: []
    ),
]

// MARK: Vietnam

private let vietnamAmerican = [
    Mission(
        id: "vietnam-us-1", theater: .vietnam, side: .unitedStates,
        title: "천둥 호위", date: "1967년 5월", place: "하노이 북서쪽 능선",
        background: "F-105가 북베트남 공습의 대부분을 떠맡고 있습니다. 날마다 같은 시각, 같은 길로 들어가는 것이 문제입니다.",
        orders: "F-105 네 대를 표적까지 호위하십시오. 세 대 이상이 통과해야 합니다. 미그-17은 저속 선회가 뛰어나니 시속 830km 아래로 내려가지 마십시오.",
        hour: 15,
        goals: [.protect("strike", atLeast: 3)],
        flights: [
            lead("오팔", .unitedStates, from: Waypoint(-34, -14, 5_000), heading: 115),
            flight("strike", "공격 편대", "f105d", .unitedStates, count: 4, from: Waypoint(-32, -12, 4_200), heading: 115,
                   .route([Waypoint(8, 6, 3_800)], speed: 245)),
            flight("migs1", "적기", "mig17f", .opponent, count: 4, from: Waypoint(-2, -14, 2_500), heading: 250, .attack("strike")),
            flight("migs2", "적기", "mig21", .opponent, count: 2, from: Waypoint(2, 18, 6_500), heading: 300, .attack("strike"), .veteran, after: 40),
        ],
        sites: [
            GroundSite(kind: .heavyGuns, east: 6, south: 5, side: .opponent),
            GroundSite(kind: .missiles, east: 14, south: -4, side: .opponent),
        ]
    ),
    Mission(
        id: "vietnam-us-2", theater: .vietnam, side: .unitedStates,
        title: "가짜 폭격대", date: "1967년 1월", place: "푹옌 비행장 상공",
        background: "전투기들이 폭격대의 항로와 속도, 무전 말투까지 흉내 내어 미그-21을 끌어냈습니다.",
        orders: "미그-21이 두 대씩 차례로 올라옵니다. 네 대를 떨어뜨리십시오. 상대가 높이와 속도를 얻기 전에 잡아야 합니다.",
        hour: 15,
        goals: [.shootDown(["migs1", "migs2", "migs3"], count: 4)],
        flights: [
            lead("그라파이트", .unitedStates, from: Waypoint(-24, -10, 5_000), heading: 110),
            flight("migs1", "적기", "mig21", .opponent, count: 2, from: Waypoint(2, -4, 2_800), heading: 280, .hunt),
            flight("migs2", "적기", "mig21", .opponent, count: 2, from: Waypoint(6, 6, 2_800), heading: 300, .hunt, after: 60),
            flight("migs3", "적기", "mig21", .opponent, count: 2, from: Waypoint(-2, 14, 3_000), heading: 330, .hunt, .veteran, after: 120),
        ],
        sites: [GroundSite(kind: .missiles, east: 8, south: 2, side: .opponent)]
    ),
    Mission(
        id: "vietnam-us-3", theater: .vietnam, side: .unitedStates,
        title: "5월의 첫 공습", date: "1972년 5월", place: "옌바이 부근",
        background: "3년 반 만에 다시 시작된 북폭의 첫날, 하루 400회가 넘는 출격이 이어졌습니다.",
        orders: "정면에서 미그-21 네 대가 옵니다. 그 아래 낮은 고도에 J-6 매복조가 숨어 있을 수 있습니다. 네 대를 떨어뜨려 공습대의 길을 여십시오.",
        hour: 9.8,
        goals: [.shootDown(["migs", "ambush"], count: 4)],
        flights: [
            lead("오이스터", .unitedStates, from: Waypoint(-26, 8, 4_800), heading: 75),
            flight("migs", "적기", "mig21", .opponent, count: 4, from: Waypoint(8, -2, 4_600), heading: 255, .hunt),
            flight("ambush", "적기", "mig19", .opponent, count: 4, from: Waypoint(-8, -12, 1_400), heading: 200, .hunt, .novice, after: 60),
        ],
        sites: [GroundSite(kind: .missiles, east: 6, south: 8, side: .opponent)]
    ),
]

private let vietnamNorth = [
    Mission(
        id: "vietnam-vn-1", theater: .vietnam, side: .opponent,
        title: "다리 위의 첫 전투", date: "1965년 4월", place: "타인호아",
        background: "북베트남의 미그가 처음으로 실전에 나섰습니다. 상대는 다리를 노리고 무겁게 짐을 실은 공격기입니다.",
        orders: "다리로 향하는 F-105 두 대를 떨어뜨리십시오. 직선으로는 따라잡을 수 없습니다. 앞을 가로질러 단번에 사격 위치를 잡으십시오.",
        hour: 10.5,
        goals: [.shootDown(["strike"], count: 2)],
        flights: [
            lead("송마", .opponent, from: Waypoint(10, -8, 3_600), heading: 230),
            flight("strike", "공격 편대", "f105d", .unitedStates, count: 4, from: Waypoint(-14, 12, 2_800), heading: 60,
                   .route([Waypoint(24, -10, 2_800), Waypoint(50, 20, 4_000)], speed: 205), .novice),
            flight("cover", "호위기", "f8e", .unitedStates, count: 2, from: Waypoint(-22, 20, 4_500), heading: 60, .escort("strike"), after: 20),
        ],
        sites: [GroundSite(kind: .lightGuns, east: 20, south: -8, side: .opponent)]
    ),
    Mission(
        id: "vietnam-vn-2", theater: .vietnam, side: .opponent,
        title: "뒤에서, 위에서", date: "1967년 8월", place: "하노이 서쪽",
        background: "미그는 지상 관제의 안내를 받아 낮게 숨어 들어간 뒤, 높이 올라가 공격대의 맨 뒤를 덮치는 전술을 익혔습니다.",
        orders: "공격대의 뒤쪽 위에서 시작합니다. 한 번에 덮쳐 세 대를 떨어뜨리고, 팬텀이 돌아서기 전에 벗어나십시오.",
        hour: 15,
        goals: [.shootDown(["strike", "escort"], count: 3)],
        flights: [
            lead("홍하", .opponent, from: Waypoint(-26, -12, 7_600), heading: 110),
            flight("strike", "공격 편대", "f105d", .unitedStates, count: 4, from: Waypoint(-14, -8, 4_600), heading: 115,
                   .route([Waypoint(46, 20, 4_400)], speed: 245)),
            flight("escort", "호위기", "f4e", .unitedStates, count: 2, from: Waypoint(-12, -6, 5_400), heading: 115, .escort("strike")),
        ],
        sites: []
    ),
    Mission(
        id: "vietnam-vn-3", theater: .vietnam, side: .opponent,
        title: "12월의 밤", date: "1972년 12월", place: "하노이 북쪽",
        background: "열하루 밤 동안 B-52가 세 대씩 줄지어 하노이로 들어왔습니다. 밤에 뜰 수 있는 미그 조종사는 열 명 남짓이었습니다.",
        orders: "10,000m 위를 지나는 B-52 세 대 가운데 한 대를 떨어뜨리십시오. 후미의 기관총 네 정과 호위 팬텀을 조심하십시오.",
        hour: 22,
        goals: [.shootDown(["bombers"], count: 1)],
        flights: [
            lead("박마", .opponent, from: Waypoint(-8, -26, 8_500), heading: 150, count: 2),
            flight("bombers", "폭격기", "b52d", .unitedStates, count: 3, from: Waypoint(-16, -14, 10_400), heading: 130,
                   .route([Waypoint(30, 24, 10_400)], speed: 230)),
            flight("escort", "호위기", "f4e", .unitedStates, count: 2, from: Waypoint(-12, -8, 9_600), heading: 130, .escort("bombers")),
        ],
        sites: []
    ),
]
