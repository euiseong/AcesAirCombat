/// Invented sorties set in real campaigns, over the real country. No real pilot, unit victory or loss is re-enacted.
/// Each is written down in kilometres around the place that stands after it, in degrees north and east.
public extension Mission {
    static let all: [Mission] =
        europeAmerican + europeGerman + pacificAmerican + pacificJapanese
        + koreaAmerican + koreaCommunist + vietnamAmerican + vietnamNorth
}

/// What flights that have no name of their own are called on the radio, each aircraft with a number after it.
extension Phrase {
    static let bandit = Phrase("적기", "Bandit")
    static let bomber = Phrase("폭격기", "Bomber")
    static let escort = Phrase("호위기", "Escort")
    static let striker = Phrase("공격 편대", "Striker")
    static let attacker = Phrase("공격기", "Attacker")
    static let raider = Phrase("공습대", "Raider")
    static let support = Phrase("지원기", "Support")
}

private func flight(
    _ id: String, _ callsign: Phrase, _ aircraft: String?, _ side: Side, count: Int,
    from start: Waypoint, heading: Double, _ duty: Duty, _ skill: Skill = .regular, after arrival: Double = 0
) -> Flight {
    Flight(id: id, callsign: callsign, aircraft: aircraft, side: side, count: count,
           start: start, heading: heading, duty: duty, skill: skill, arrival: arrival)
}

/// The player's own flight of four.
private func lead(_ callsign: Phrase, _ side: Side, from start: Waypoint, heading: Double, count: Int = 4) -> Flight {
    flight("lead", callsign, nil, side, count: count, from: start, heading: heading, .followPlayer, .veteran)
}

// MARK: Europe

private let europeAmerican = [
    Mission(
        id: "europe-us-1", region: .harz, side: .unitedStates,
        title: Phrase("베를린으로 가는 길", "The Road to Berlin"), date: Phrase("1944년 3월", "March 1944"), place: Phrase("독일 북부 평원", "North German Plain"),
        background: Phrase(
            "미 제8공군이 베를린을 한낮에 폭격하기 시작했습니다. 전투기들이 구간을 나누어 폭격기를 끝까지 호위합니다.",
            "The US Eighth Air Force has begun to bomb Berlin by daylight. Fighters share out the route among them and stay with the bombers all the way."
        ),
        orders: Phrase(
            "맡은 구간이 끝날 때까지 B-17 편대를 지키십시오. Bf 109 두 개 편대가 차례로 올라오고 있습니다. 폭격기에서 멀리 떨어지지 마십시오.",
            "Guard the B-17 formation to the end of your stretch of the route. Two flights of Bf 109s are climbing up, one after the other. Do not stray far from the bombers."
        ),
        hour: 13,
        goals: [.protect("bombers", atLeast: 4)],
        flights: [
            lead(Phrase("머스터드", "Mustard"), .unitedStates, from: Waypoint(-2, 8, 7_600), heading: 90),
            flight("bombers", .bomber, "b17g", .unitedStates, count: 6, from: Waypoint(0, 6, 7_000), heading: 90,
                   .route([Waypoint(45, 6, 7_000)], speed: 103)),
            flight("bandits1", .bandit, "bf109g", .opponent, count: 3, from: Waypoint(24, -8, 8_000), heading: 250, .attack("bombers"), .novice),
            flight("bandits2", .bandit, "bf109g", .opponent, count: 2, from: Waypoint(42, 20, 7_800), heading: 290, .attack("bombers"), .novice, after: 130),
        ],
        sites: []
    ).placed(at: 52.40, 11.00),
    Mission(
        id: "europe-us-2", region: .normandy, side: .unitedStates,
        title: Phrase("교두보 위의 우산", "Umbrella over the Beachhead"), date: Phrase("1944년 6월", "June 1944"), place: Phrase("노르망디 해안", "Normandy coast"),
        background: Phrase(
            "상륙한 병력과 보급선 위를 연합군 전투기가 새벽부터 밤까지 교대로 덮고 있습니다.",
            "From dawn to dusk Allied fighters take turns to cover the troops ashore and the ships that supply them."
        ),
        orders: Phrase(
            "해안을 향해 낮게 들어오는 Bf 109 편대를 막고 세 대를 떨어뜨리십시오. 낮은 고도에서는 속도를 잃으면 되찾기 어렵습니다.",
            "Stop the Bf 109s coming in low toward the coast and shoot down three. Down here, speed once lost is hard to win back."
        ),
        hour: 8,
        goals: [.shootDown(["bandits1", "bandits2"], count: 3)],
        flights: [
            lead(Phrase("코럴", "Coral"), .unitedStates, from: Waypoint(0, 0, 2_200), heading: 150),
            flight("bandits1", .bandit, "bf109g", .opponent, count: 4, from: Waypoint(6, 15, 900), heading: 330, .hunt, .novice),
            flight("bandits2", .bandit, "bf109g", .opponent, count: 2, from: Waypoint(-14, 14, 1_500), heading: 40, .hunt, .novice, after: 90),
        ],
        sites: []
    ).placed(at: 49.35, -0.88),
    Mission(
        id: "europe-us-3", region: .ardennes, side: .unitedStates,
        title: Phrase("눈 덮인 숲", "Snow on the Forest"), date: Phrase("1944년 12월", "December 1944"), place: Phrase("아르덴", "The Ardennes"),
        background: Phrase(
            "짙은 안개가 일주일 넘게 두 나라 공군을 묶어 두었습니다. 날이 개자 양쪽 모두 한꺼번에 떠올랐습니다.",
            "Thick fog kept both air forces on the ground for more than a week. When the sky cleared, both sides took off at once."
        ),
        orders: Phrase(
            "전선 상공의 적 전투기 세 대를 떨어뜨리십시오. 새로 배치된 Fw 190D-9가 섞여 있습니다. 높은 속도에서도 잘 도는 상대이니 고도의 이점을 지키십시오.",
            "Shoot down three of the enemy fighters over the front. The newly arrived Fw 190D-9 is among them. It turns well even at high speed, so keep the advantage of height."
        ),
        hour: 11,
        goals: [.shootDown(["bandits1", "bandits2"], count: 3)],
        flights: [
            lead(Phrase("올리브", "Olive"), .unitedStates, from: Waypoint(-6, 6, 4_500), heading: 60),
            flight("bandits1", .bandit, "bf109g", .opponent, count: 4, from: Waypoint(9, -3, 4_000), heading: 240, .hunt, .novice),
            flight("bandits2", .bandit, "fw190d9", .opponent, count: 2, from: Waypoint(18, 8, 5_200), heading: 280, .hunt, .novice, after: 90),
        ],
        sites: []
    ).placed(at: 50.00, 5.715),
]

private let europeGerman = [
    Mission(
        id: "europe-de-1", region: .harz, side: .opponent,
        title: Phrase("폭격기 요격", "Bomber Interception"), date: Phrase("1944년 5월", "May 1944"), place: Phrase("독일 중부", "Central Germany"),
        background: Phrase(
            "연합군 폭격기가 합성 연료 공장을 노리기 시작했습니다. 연료가 끊기면 전투기도 뜰 수 없습니다.",
            "Allied bombers have begun to strike the synthetic fuel plants. Without fuel no fighter can fly."
        ),
        orders: Phrase(
            "B-17을 두 대 이상 떨어뜨리십시오. 기총좌가 사방을 향하고 있으니 뒤에서 천천히 다가가지 말고, 옆이나 앞에서 빠르게 스쳐 지나가십시오.",
            "Shoot down at least two B-17s. Their guns cover every direction, so do not creep up from behind: slash past from the side or from ahead, and fast."
        ),
        hour: 12,
        goals: [.shootDown(["bombers"], count: 2)],
        flights: [
            lead(Phrase("코르모란", "Kormoran"), .opponent, from: Waypoint(16, -4, 8_000), heading: 250),
            flight("bombers", .bomber, "b17g", .unitedStates, count: 5, from: Waypoint(0, 0, 7_000), heading: 90,
                   .route([Waypoint(48, 0, 7_000)], speed: 103)),
            flight("escort", .escort, "p51d", .unitedStates, count: 2, from: Waypoint(-3, 2, 7_900), heading: 90, .escort("bombers"), after: 60),
        ],
        sites: []
    ).placed(at: 52.19, 10.97),
    Mission(
        id: "europe-de-2", region: .ruhr, side: .opponent,
        title: Phrase("공장 위의 전투", "Battle over the Factories"), date: Phrase("1944년 9월", "September 1944"), place: Phrase("독일 서부", "Western Germany"),
        background: Phrase(
            "호위 전투기들이 폭격기 곁을 떠나 앞서 나가며 독일 전투기를 찾아다닙니다. 어디서나 먼저 발견하는 쪽이 유리합니다.",
            "The escort fighters now leave the bombers and range ahead, looking for German fighters. Everywhere the side that sees the other first has the advantage."
        ),
        orders: Phrase(
            "낮게 훑고 지나가는 P-47 편대를 막으십시오. P-47은 강하에서 따라갈 수 없으니 급강하로 끌려 내려가지 마십시오.",
            "Stop the P-47s sweeping past at low level. You cannot stay with a P-47 in a dive, so do not let one draw you down."
        ),
        hour: 15,
        goals: [.shootDown(["raiders"], count: 3)],
        flights: [
            lead(Phrase("팔케", "Falke"), .opponent, from: Waypoint(3, -8, 3_500), heading: 200),
            flight("raiders", .bandit, "p47d", .unitedStates, count: 4, from: Waypoint(-3, 8, 2_300), heading: 20, .hunt, .novice),
        ],
        sites: []
    ).placed(at: 51.45, 7.00),
    Mission(
        id: "europe-de-3", region: .ruhr, side: .opponent,
        title: Phrase("돌아가는 길", "The Way Home"), date: Phrase("1945년 1월 1일", "January 1, 1945"), place: Phrase("네덜란드 국경", "Dutch border"),
        background: Phrase(
            "약 천 대가 새벽의 연합군 비행장을 기습했지만, 돌아오는 길에 많은 조종사를 잃었습니다.",
            "About a thousand aircraft surprised the Allied airfields at dawn, but many of the pilots were lost on the way back."
        ),
        orders: Phrase(
            "살아서 돌아가는 것이 임무입니다. 동쪽의 귀환 지점까지 가십시오. P-51 두 대와 P-47 두 대가 길목을 지키고 있습니다.",
            "Your mission is to get home alive. Fly to the return point in the east. Two P-51s and two P-47s are waiting along the way."
        ),
        hour: 9.5,
        goals: [.reach(Waypoint(48, -4, 0), within: 4_000)],
        flights: [
            lead(Phrase("하비히트", "Habicht"), .opponent, from: Waypoint(-4, 2, 500), heading: 85),
            flight("patrol1", .bandit, "p51d", .unitedStates, count: 2, from: Waypoint(16, -8, 2_500), heading: 200, .hunt, .novice),
            flight("patrol2", .bandit, "p47d", .unitedStates, count: 2, from: Waypoint(36, 12, 2_800), heading: 320, .hunt, .novice, after: 120),
        ],
        sites: [GroundSite(kind: .lightGuns, east: 8, south: -2.5, side: .unitedStates)]
    ).placed(at: 51.62, 5.75),
]

// MARK: The Pacific

private let pacificAmerican = [
    Mission(
        id: "pacific-us-1", region: .rabaul, side: .unitedStates,
        title: Phrase("라바울 상공", "Over Rabaul"), date: Phrase("1944년 1월", "January 1944"), place: Phrase("뉴브리튼섬", "New Britain"),
        background: Phrase(
            "솔로몬 제도의 새 비행장에서 출격한 전투기들이 라바울의 일본 항공대를 날마다 끌어냅니다.",
            "Flying from new airfields in the Solomon Islands, the fighters draw out the Japanese air units at Rabaul day after day."
        ),
        orders: Phrase(
            "제로기 다섯 대가 섬 위로 올라오고 있습니다. 시속 320km 아래에서 함께 돌면 이길 수 없습니다. 위에서 덮치고 그대로 빠져나가십시오.",
            "Five Zeros are climbing over the island. Turn with them below 320 km/h and you will lose. Strike from above and keep going."
        ),
        hour: 10,
        goals: [.shootDown(["zeros1", "zeros2"], count: 2)],
        flights: [
            lead(Phrase("아이언", "Iron"), .unitedStates, from: Waypoint(-8, 8, 6_200), heading: 45),
            flight("zeros1", .bandit, "a6m5", .opponent, count: 3, from: Waypoint(4, -4, 3_800), heading: 225, .hunt, .novice),
            flight("zeros2", .bandit, "a6m5", .opponent, count: 2, from: Waypoint(10, 4, 4_800), heading: 270, .hunt, .novice, after: 150),
        ],
        sites: []
    ).placed(at: -4.25, 152.20),
    Mission(
        id: "pacific-us-2", region: .marianas, side: .unitedStates,
        title: Phrase("함대를 향한 공습대", "Raid on the Fleet"), date: Phrase("1944년 6월 19일", "June 19, 1944"), place: Phrase("마리아나 서쪽 바다", "West of the Marianas"),
        background: Phrase(
            "필리핀해 해전 첫날, 레이더가 240km 밖에서 공습대를 잡았습니다. 적은 6,000m 부근에서 대형을 다시 짜느라 귀중한 시간을 보냈습니다.",
            "On the first day of the Battle of the Philippine Sea, radar picked up the raid 240 km out. The enemy lost precious time near 6,000 m, forming up again."
        ),
        orders: Phrase(
            "공습대가 함대에 닿기 전에 막으십시오. 세 대 넘게 통과하면 실패입니다. F6F 두 대가 함께 나섭니다. 호위기보다 공습대를 먼저 노리십시오.",
            "Stop the raid before it reaches the fleet. If more than three get through, you have failed. Two F6Fs are with you. Go for the raiders before their escort."
        ),
        hour: 10.6,
        goals: [.stop("raid", atMost: 3)],
        flights: [
            lead(Phrase("바이퍼", "Viper"), .unitedStates, from: Waypoint(10, 0, 7_000), heading: 270),
            flight("support", .support, "f6f5", .unitedStates, count: 2, from: Waypoint(11, 3, 7_200), heading: 270, .attack("raid")),
            flight("raid", .raider, "a6m5", .opponent, count: 6, from: Waypoint(-10, 0, 5_800), heading: 90,
                   .route([Waypoint(38, 0, 5_000)], speed: 105), .novice),
            flight("cover", .escort, "a6m5", .opponent, count: 2, from: Waypoint(-11, -1, 6_600), heading: 90, .escort("raid"), .novice),
        ],
        sites: []
    ).placed(at: 14.75, 144.75),
    Mission(
        id: "pacific-us-3", region: .okinawa, side: .unitedStates,
        title: Phrase("초계선 15번", "Picket Station 15"), date: Phrase("1945년 4월", "April 1945"), place: Phrase("오키나와 북쪽", "North of Okinawa"),
        background: Phrase(
            "오키나와를 둘러싼 레이더 초계함들이 날마다 몰려오는 공격기를 가장 먼저 마주합니다.",
            "The radar picket ships around Okinawa are the first to meet the attackers that come in day after day."
        ),
        orders: Phrase(
            "초계함을 향해 낮게 들어오는 두 무리를 막으십시오. 모두 합쳐 여섯 대를 떨어뜨려야 합니다. 두 번째 무리에는 빠른 Ki-84가 있습니다.",
            "Stop the two groups coming in low toward the picket ship. You must shoot down six in all. The fast Ki-84 is in the second group."
        ),
        hour: 16,
        goals: [.shootDown(["low", "high"], count: 6)],
        flights: [
            lead(Phrase("델타", "Delta"), .unitedStates, from: Waypoint(0, 6, 3_000), heading: 0),
            flight("low", .bandit, "a6m5", .opponent, count: 5, from: Waypoint(2, -12, 800), heading: 180,
                   .route([Waypoint(1, 34, 600)], speed: 100), .novice),
            flight("high", .bandit, "ki84", .opponent, count: 3, from: Waypoint(-12, -12, 3_600), heading: 140, .hunt, after: 60),
        ],
        sites: []
    ).placed(at: 27.25, 127.75),
]

private let pacificJapanese = [
    Mission(
        id: "pacific-jp-1", region: .rabaul, side: .opponent,
        title: Phrase("화산섬 방어", "Defending the Volcano"), date: Phrase("1944년 1월", "January 1944"), place: Phrase("라바울", "Rabaul"),
        background: Phrase(
            "라바울의 전투기는 매일 줄어들고, 보충되는 조종사는 갈수록 어려집니다.",
            "There are fewer fighters at Rabaul every day, and replacement pilots are ever harder to find."
        ),
        orders: Phrase(
            "F4U 편대가 높은 곳에서 덮쳐 올 것입니다. 첫 공격을 급선회로 피하고, 속도를 잃은 상대를 선회전으로 끌어들이십시오. 두 대를 떨어뜨리면 됩니다.",
            "F4Us will dive on you from high above. Dodge the first attack with a hard turn, then draw an opponent that has lost its speed into a turning fight. Shoot down two."
        ),
        hour: 9,
        goals: [.shootDown(["corsairs"], count: 2)],
        flights: [
            lead(Phrase("하야부사", "Hayabusa"), .opponent, from: Waypoint(6, 0, 4_600), heading: 230, count: 4),
            flight("corsairs", .bandit, "f4u1d", .unitedStates, count: 4, from: Waypoint(-8, 9, 5_600), heading: 50, .hunt, .novice),
        ],
        sites: []
    ).placed(at: -4.25, 152.20),
    Mission(
        id: "pacific-jp-2", region: .leyte, side: .opponent,
        title: Phrase("레이테로 가는 폭격기", "Bombers for Leyte"), date: Phrase("1944년 11월", "November 1944"), place: Phrase("필리핀 레이테섬", "Leyte, Philippines"),
        background: Phrase(
            "미군이 레이테에 상륙한 뒤, 일본은 필리핀에 남은 항공 전력을 모두 쏟아붓고 있습니다.",
            "Since the American landing on Leyte, Japan is throwing in all the air power it has left in the Philippines."
        ),
        orders: Phrase(
            "G4M 폭격기 다섯 대를 호위하십시오. 두 대 이상이 목표까지 가야 합니다. G4M은 불이 쉽게 붙으니 적이 사격 위치에 들기 전에 막아야 합니다.",
            "Escort five G4M bombers. At least two must reach the target. The G4M catches fire easily, so stop the enemy before they are in position to shoot."
        ),
        hour: 7,
        goals: [.protect("bombers", atLeast: 2)],
        flights: [
            lead(Phrase("키쿠", "Kiku"), .opponent, from: Waypoint(-3, 0, 4_600), heading: 90),
            flight("bombers", .bomber, "g4m", .opponent, count: 5, from: Waypoint(0, 0, 4_000), heading: 90,
                   .route([Waypoint(38, 0, 4_000)], speed: 95)),
            flight("hellcats", .bandit, "f6f5", .unitedStates, count: 2, from: Waypoint(24, -10, 4_800), heading: 240, .attack("bombers"), .novice),
            flight("late", .bandit, "f6f5", .unitedStates, count: 2, from: Waypoint(40, 12, 5_000), heading: 290, .attack("bombers"), .novice, after: 120),
        ],
        sites: []
    ).placed(at: 11.10, 124.75),
    Mission(
        id: "pacific-jp-3", region: .kanto, side: .opponent,
        title: Phrase("본토 상공", "Over the Homeland"), date: Phrase("1945년 2월", "February 1945"), place: Phrase("간토 앞바다", "Off Kanto"),
        background: Phrase(
            "미 항공모함이 처음으로 도쿄 부근 비행장들을 직접 공격했습니다.",
            "For the first time, American carriers have struck the airfields around Tokyo directly."
        ),
        orders: Phrase(
            "해안을 넘어오는 F6F 전투기 소탕대를 막으십시오. 두 편대가 시간 차를 두고 옵니다. 두 대를 떨어뜨리십시오.",
            "Stop the sweep of F6F fighters crossing the coast. Two flights come some time apart. Shoot down two."
        ),
        hour: 8,
        goals: [.shootDown(["sweep1", "sweep2"], count: 2)],
        flights: [
            lead(Phrase("츠바메", "Tsubame"), .opponent, from: Waypoint(0, -6, 5_200), heading: 150),
            flight("sweep1", .bandit, "f6f5", .unitedStates, count: 4, from: Waypoint(6, 9, 4_600), heading: 330, .hunt, .novice),
            flight("sweep2", .bandit, "f6f5", .unitedStates, count: 2, from: Waypoint(-10, 14, 5_400), heading: 20, .hunt, after: 120),
        ],
        sites: []
    ).placed(at: 35.30, 140.35),
]

// MARK: Korea

private let koreaAmerican = [
    Mission(
        id: "korea-us-1", region: .yalu, side: .unitedStates,
        title: Phrase("압록강 초계", "Yalu Patrol"), date: Phrase("1952년 9월", "September 1952"), place: Phrase("평안북도 상공", "Over North Pyongan"),
        background: Phrase(
            "전투기들은 김포와 수원에서 320km를 날아와 20분 남짓만 머물 수 있습니다. 미그는 강 건너에서 고도를 잡고 내려옵니다.",
            "The fighters fly 320 km from Kimpo and Suwon and can stay for only about 20 minutes. The MiGs gain their height beyond the river, then come down."
        ),
        orders: Phrase(
            "미그 여섯 대가 남쪽으로 내려오고 있습니다. F-86F 한 편대와 함께 두 대를 떨어뜨리십시오. 9,000m 위에서는 미그가 유리하니, 높이 달아나는 적은 쫓지 마십시오.",
            "Six MiGs are heading south. Together with a flight of F-86Fs, shoot down two. Above 9,000 m the MiG has the advantage, so do not chase one that climbs away."
        ),
        hour: 14,
        goals: [.shootDown(["migs1", "migs2"], count: 2)],
        flights: [
            lead(Phrase("재규어", "Jaguar"), .unitedStates, from: Waypoint(-4, 14, 6_500), heading: 20),
            flight("support", .support, "f86f", .unitedStates, count: 4, from: Waypoint(-7, 15, 6_900), heading: 20, .attack("migs1"), .veteran),
            flight("migs1", .bandit, "mig15bis", .opponent, count: 4, from: Waypoint(4, -10, 5_000), heading: 200, .hunt, .novice),
            flight("migs2", .bandit, "mig15bis", .opponent, count: 2, from: Waypoint(-6, -14, 5_500), heading: 170, .hunt, .novice, after: 40),
        ],
        sites: []
    ).placed(at: 40.00, 125.00),
    Mission(
        id: "korea-us-2", region: .yalu, side: .unitedStates,
        title: Phrase("강변의 철교", "Bridge on the River"), date: Phrase("1951년 4월", "April 1951"), place: Phrase("신의주", "Sinuiju"),
        background: Phrase(
            "B-29가 압록강 철교를 대낮에 공격합니다. 다리는 미그 기지에서 몇 분 거리입니다.",
            "B-29s attack the railway bridge over the Yalu in broad daylight. It is only minutes from the MiG bases."
        ),
        orders: Phrase(
            "B-29 다섯 대 가운데 세 대 이상을 지켜 폭격 구간을 통과시키십시오. 미그의 37mm 포는 한 발로도 폭격기를 떨어뜨릴 수 있습니다.",
            "Guard the five B-29s and see at least three of them through the bombing run. A single 37 mm shell from a MiG can bring down a bomber."
        ),
        hour: 11,
        goals: [.protect("bombers", atLeast: 3)],
        flights: [
            lead(Phrase("인디고", "Indigo"), .unitedStates, from: Waypoint(3, 6, 6_600), heading: 315),
            flight("bombers", .bomber, "b29", .unitedStates, count: 5, from: Waypoint(0, 4, 5_200), heading: 315,
                   .route([Waypoint(-34, -30, 5_200)], speed: 125)),
            flight("migs1", .bandit, "mig15bis", .opponent, count: 3, from: Waypoint(-20, -30, 7_500), heading: 150, .attack("bombers"), .novice),
            flight("migs2", .bandit, "mig15bis", .opponent, count: 2, from: Waypoint(-44, -14, 8_000), heading: 100, .attack("bombers"), .novice, after: 120),
        ],
        sites: [GroundSite(kind: .heavyGuns, east: -27, south: -23, side: .opponent)]
    ).placed(at: 39.827, 124.795),
    Mission(
        id: "korea-us-3", region: .yalu, side: .unitedStates,
        title: Phrase("서해의 섬", "Island in the Yellow Sea"), date: Phrase("1951년 11월", "November 1951"), place: Phrase("대화도 부근", "Near Taehwa-do"),
        background: Phrase(
            "압록강 어귀의 섬을 두고 양쪽이 다투고 있습니다. 프로펠러 전투기와 제트기가 한 하늘에서 마주치는 마지막 시기입니다.",
            "Both sides are fighting over an island at the mouth of the Yalu. It is the last time that propeller fighters and jets meet in one sky."
        ),
        orders: Phrase(
            "섬으로 향하는 La-11 편대를 막고, 뒤따르는 미그를 상대하십시오. 모두 세 대를 떨어뜨리면 됩니다. La-11은 느리지만 작게 돕니다.",
            "Stop the La-11s heading for the island, then take on the MiGs that follow them. Shoot down three in all. The La-11 is slow, but it turns tightly."
        ),
        hour: 15.5,
        goals: [.shootDown(["las", "migs"], count: 3)],
        flights: [
            lead(Phrase("시에라", "Sierra"), .unitedStates, from: Waypoint(10, 12, 5_500), heading: 310),
            flight("las", .bandit, "la11", .opponent, count: 4, from: Waypoint(-8, -4, 3_000), heading: 200,
                   .route([Waypoint(-24, 46, 2_500)], speed: 120), .novice),
            flight("migs", .bandit, "mig15bis", .opponent, count: 2, from: Waypoint(4, -24, 7_500), heading: 190, .hunt, .novice, after: 160),
        ],
        sites: []
    ).placed(at: 39.674, 124.783),
]

private let koreaCommunist = [
    Mission(
        id: "korea-op-1", region: .suwon, side: .opponent,
        title: Phrase("전쟁의 첫 여름", "First Summer of the War"), date: Phrase("1950년 7월", "July 1950"), place: Phrase("서울 남쪽", "South of Seoul"),
        background: Phrase(
            "개전 직후 북한 공군은 130여 대로 출발했지만, 일본에서 날아온 미군 제트기를 처음 마주했습니다.",
            "The North Korean air force began the war with some 130 aircraft. Now it meets American jets from Japan for the first time."
        ),
        orders: Phrase(
            "F-80 두 대가 낮게 날며 지상 부대를 찾고, 다른 두 대가 뒤에서 따라옵니다. 합쳐서 두 대를 떨어뜨리십시오. 제트기를 뒤에서 쫓지 말고, 높은 곳에서 앞을 가로막으십시오.",
            "Two F-80s are flying low in search of ground troops, and two more follow behind. Shoot down two in all. Do not chase jets from behind: cut them off from above."
        ),
        hour: 12,
        goals: [.shootDown(["strike", "jets"], count: 2)],
        flights: [
            lead(Phrase("백두", "Paektu"), .opponent, from: Waypoint(0, -6, 3_000), heading: 180),
            flight("strike", .attacker, "f80c", .unitedStates, count: 2, from: Waypoint(-2, 9, 1_500), heading: 10,
                   .route([Waypoint(2, -14, 1_300), Waypoint(-8, -26, 1_300), Waypoint(-14, 30, 1_800)], speed: 135)),
            flight("jets", .bandit, "f80c", .unitedStates, count: 2, from: Waypoint(-4, 20, 2_600), heading: 10, .hunt, .novice, after: 30),
        ],
        sites: []
    ).placed(at: 37.50, 127.00),
    Mission(
        id: "korea-op-2", region: .yalu, side: .opponent,
        title: Phrase("남시의 폭격기", "Bombers over Namsi"), date: Phrase("1951년 10월", "October 1951"), place: Phrase("평안북도 남시", "Namsi, North Pyongan"),
        background: Phrase(
            "건설 중인 비행장을 노리고 B-29가 대낮에 올라왔습니다. 이 무렵의 손실로 미군은 주간 폭격을 그만두게 됩니다.",
            "B-29s have come by day to bomb an airfield under construction. The losses of these weeks will make the Americans give up daylight bombing."
        ),
        orders: Phrase(
            "B-29를 두 대 떨어뜨리십시오. 세이버가 위에서 덮고 있습니다. MiG-15 두 대가 함께 들어갑니다. 동료가 호위기를 붙드는 사이에 폭격기로 곧장 들어가십시오.",
            "Shoot down two B-29s. Sabres are covering them from above. Two MiG-15s go in with you. While your comrades hold the escort, go straight for the bombers."
        ),
        hour: 9.7,
        goals: [.shootDown(["bombers"], count: 2)],
        flights: [
            lead(Phrase("랴오둥", "Liaodong"), .opponent, from: Waypoint(-14, -22, 7_400), heading: 140),
            flight("support", .support, "mig15bis", .opponent, count: 2, from: Waypoint(-11, -24, 7_800), heading: 140, .attack("bombers"), .veteran),
            flight("bombers", .bomber, "b29", .unitedStates, count: 3, from: Waypoint(4, 4, 6_100), heading: 280,
                   .route([Waypoint(-54, -6.5, 6_100)], speed: 125)),
            flight("sabres", .escort, "f86f", .unitedStates, count: 3, from: Waypoint(7, 6, 7_800), heading: 280, .escort("bombers"), .novice),
        ],
        sites: []
    ).placed(at: 39.85, 125.20),
    Mission(
        id: "korea-op-3", region: .yalu, side: .opponent,
        title: Phrase("강 건너의 세이버", "Sabres across the River"), date: Phrase("1953년 5월", "May 1953"), place: Phrase("미그 회랑", "MiG Alley"),
        background: Phrase(
            "휴전 협상이 막바지에 이르렀지만, 하늘의 싸움은 전쟁 중 가장 격렬합니다.",
            "The armistice talks are nearly over, but the fighting in the air is the fiercest of the war."
        ),
        orders: Phrase(
            "세이버 네 대가 강을 따라 초계 중입니다. MiG-15 두 대와 함께 두 대를 떨어뜨리십시오. 불리하면 위로 올라가십시오. 세이버는 따라오지 못합니다.",
            "Four Sabres are patrolling along the river. Together with two MiG-15s, shoot down two. If it goes badly, climb: a Sabre cannot follow you up."
        ),
        hour: 17,
        goals: [.shootDown(["sabres"], count: 2)],
        flights: [
            lead(Phrase("창장", "Changjiang"), .opponent, from: Waypoint(2, -16, 5_000), heading: 190),
            flight("support", .support, "mig15bis", .opponent, count: 2, from: Waypoint(5, -17, 5_400), heading: 190, .hunt, .veteran),
            flight("sabres", .bandit, "f86f", .unitedStates, count: 4, from: Waypoint(-2, 14, 4_000), heading: 10, .hunt, .novice),
        ],
        sites: []
    ).placed(at: 40.00, 124.60),
]

// MARK: Vietnam

private let vietnamAmerican = [
    Mission(
        id: "vietnam-us-1", region: .hanoi, side: .unitedStates,
        title: Phrase("천둥 호위", "Thunder Escort"), date: Phrase("1967년 5월", "May 1967"), place: Phrase("하노이 북서쪽 능선", "Ridge northwest of Hanoi"),
        background: Phrase(
            "F-105가 북베트남 공습의 대부분을 떠맡고 있습니다. 날마다 같은 시각, 같은 길로 들어가는 것이 문제입니다.",
            "The F-105 carries most of the bombing of North Vietnam. The trouble is that it goes in at the same hour, by the same route, every day."
        ),
        orders: Phrase(
            "F-105 네 대를 표적까지 호위하십시오. 두 대 이상이 통과해야 합니다. 미그-17은 저속 선회가 뛰어나니 시속 830km 아래로 내려가지 마십시오.",
            "Escort four F-105s to the target. At least two must get through. The MiG-17 turns superbly at low speed, so do not drop below 830 km/h."
        ),
        hour: 15,
        goals: [.protect("strike", atLeast: 2)],
        flights: [
            lead(Phrase("오팔", "Opal"), .unitedStates, from: Waypoint(-34, -14, 5_000), heading: 115),
            flight("strike", .striker, "f105d", .unitedStates, count: 4, from: Waypoint(-32, -12, 4_200), heading: 115,
                   .route([Waypoint(8, 6, 3_800)], speed: 257)),
            flight("migs1", .bandit, "mig17f", .opponent, count: 4, from: Waypoint(-2, -14, 2_500), heading: 250, .attack("strike"), .novice),
            flight("migs2", .bandit, "mig21", .opponent, count: 2, from: Waypoint(2, 18, 6_500), heading: 300, .attack("strike"), .novice, after: 60),
        ],
        sites: [
            GroundSite(kind: .heavyGuns, east: 6, south: 5, side: .opponent),
            GroundSite(kind: .missiles, east: 14, south: -4, side: .opponent),
        ]
    ).placed(at: 21.18, 105.874, turned: 25),
    Mission(
        id: "vietnam-us-2", region: .hanoi, side: .unitedStates,
        title: Phrase("가짜 폭격대", "The False Bombers"), date: Phrase("1967년 1월", "January 1967"), place: Phrase("푹옌 비행장 상공", "Over Phuc Yen airfield"),
        background: Phrase(
            "전투기들이 폭격대의 항로와 속도, 무전 말투까지 흉내 내어 미그-21을 끌어냈습니다.",
            "Fighters copied the route, the speed and even the radio talk of the bombers to lure the MiG-21s up."
        ),
        orders: Phrase(
            "미그-21이 두 대씩 차례로 올라옵니다. 팬텀 두 대와 함께 세 대를 떨어뜨리십시오. 상대가 높이와 속도를 얻기 전에 잡아야 합니다.",
            "The MiG-21s come up two at a time. Together with two Phantoms, shoot down three. Catch them before they gain height and speed."
        ),
        hour: 15,
        goals: [.shootDown(["migs1", "migs2", "migs3"], count: 3)],
        flights: [
            lead(Phrase("그라파이트", "Graphite"), .unitedStates, from: Waypoint(-24, -10, 5_000), heading: 110),
            flight("support", .support, "f4e", .unitedStates, count: 2, from: Waypoint(-25, -13, 5_400), heading: 110, .hunt),
            flight("migs1", .bandit, "mig21", .opponent, count: 2, from: Waypoint(2, -4, 2_800), heading: 280, .hunt, .novice),
            flight("migs2", .bandit, "mig21", .opponent, count: 2, from: Waypoint(6, 6, 2_800), heading: 300, .hunt, .novice, after: 80),
            flight("migs3", .bandit, "mig21", .opponent, count: 2, from: Waypoint(-2, 14, 3_000), heading: 330, .hunt, .novice, after: 160),
        ],
        sites: [GroundSite(kind: .missiles, east: 8, south: 2, side: .opponent)]
    ).placed(at: 21.221, 105.807),
    Mission(
        id: "vietnam-us-3", region: .hanoi, side: .unitedStates,
        title: Phrase("5월의 첫 공습", "First Strike of May"), date: Phrase("1972년 5월", "May 1972"), place: Phrase("옌바이 부근", "Near Yen Bai"),
        background: Phrase(
            "3년 반 만에 다시 시작된 북폭의 첫날, 하루 400회가 넘는 출격이 이어졌습니다.",
            "Bombing of the North resumed after three and a half years. More than 400 sorties were flown on the first day."
        ),
        orders: Phrase(
            "정면에서 미그-21 세 대가 옵니다. 그 아래 낮은 고도에 J-6 매복조가 숨어 있을 수 있습니다. 팬텀 두 대와 함께 세 대를 떨어뜨려 공습대의 길을 여십시오.",
            "Three MiG-21s are coming head-on. Below them, J-6s may be lying in ambush at low altitude. Together with two Phantoms, shoot down three and open the way for the strike."
        ),
        hour: 9.8,
        goals: [.shootDown(["migs", "ambush"], count: 3)],
        flights: [
            lead(Phrase("오이스터", "Oyster"), .unitedStates, from: Waypoint(-26, 8, 4_800), heading: 75),
            flight("support", .support, "f4e", .unitedStates, count: 2, from: Waypoint(-27, 5, 5_200), heading: 75, .hunt),
            flight("migs", .bandit, "mig21", .opponent, count: 3, from: Waypoint(8, -2, 4_600), heading: 255, .hunt, .novice),
            flight("ambush", .bandit, "mig19", .opponent, count: 4, from: Waypoint(-8, -12, 1_400), heading: 200, .hunt, .novice, after: 100),
        ],
        sites: [GroundSite(kind: .missiles, east: 6, south: 8, side: .opponent)]
    ).placed(at: 21.50, 105.25),
]

private let vietnamNorth = [
    Mission(
        id: "vietnam-vn-1", region: .thanhHoa, side: .opponent,
        title: Phrase("다리 위의 첫 전투", "First Fight at the Bridge"), date: Phrase("1965년 4월", "April 1965"), place: Phrase("타인호아", "Thanh Hoa"),
        background: Phrase(
            "북베트남의 미그가 처음으로 실전에 나섰습니다. 상대는 다리를 노리고 무겁게 짐을 실은 공격기입니다.",
            "North Vietnam's MiGs go into combat for the first time. Their opponents are heavily loaded attack aircraft sent against the bridge."
        ),
        orders: Phrase(
            "다리로 향하는 F-105 두 대를 떨어뜨리십시오. 직선으로는 따라잡을 수 없습니다. 앞을 가로질러 단번에 사격 위치를 잡으십시오.",
            "Shoot down two of the F-105s heading for the bridge. You cannot catch them in a straight line. Cut across their path and get into firing position on the first try."
        ),
        hour: 10.5,
        goals: [.shootDown(["strike"], count: 2)],
        flights: [
            lead(Phrase("송마", "Song Ma"), .opponent, from: Waypoint(10, -8, 3_600), heading: 230),
            flight("strike", .striker, "f105d", .unitedStates, count: 4, from: Waypoint(-14, 12, 2_800), heading: 60,
                   .route([Waypoint(24, -10, 2_800), Waypoint(50, 20, 4_000)], speed: 190), .novice),
            flight("cover", .escort, "f8e", .unitedStates, count: 2, from: Waypoint(-22, 20, 4_500), heading: 60, .escort("strike"), .novice, after: 90),
        ],
        sites: [GroundSite(kind: .lightGuns, east: 20, south: -8, side: .opponent)]
    ).placed(at: 19.755, 105.583),
    Mission(
        id: "vietnam-vn-2", region: .hanoi, side: .opponent,
        title: Phrase("뒤에서, 위에서", "From Behind, from Above"), date: Phrase("1967년 8월", "August 1967"), place: Phrase("땀다오 산줄기", "Tam Dao Ridge"),
        background: Phrase(
            "미그는 지상 관제의 안내를 받아 낮게 숨어 들어간 뒤, 높이 올라가 공격대의 맨 뒤를 덮치는 전술을 익혔습니다.",
            "Guided from the ground, the MiGs have learned to sneak in low, climb high and fall upon the rear of a strike force."
        ),
        orders: Phrase(
            "공격대의 뒤쪽 위에서 시작합니다. 한 번에 덮쳐 두 대를 떨어뜨리고, 앞서 간 팬텀이 되돌아오기 전에 벗어나십시오.",
            "You start behind the strike force and above it. Swoop down once, shoot down two, and be gone before the Phantoms that flew ahead can come back."
        ),
        hour: 15,
        goals: [.shootDown(["strike", "escort"], count: 2)],
        flights: [
            lead(Phrase("홍하", "Hong Ha"), .opponent, from: Waypoint(-26, -12, 7_600), heading: 110),
            flight("strike", .striker, "f105d", .unitedStates, count: 4, from: Waypoint(-17.8, -9.3, 4_600), heading: 115,
                   .route([Waypoint(56, 24.5, 4_400)], speed: 200), .novice),
            flight("escort", .escort, "f4e", .unitedStates, count: 2, from: Waypoint(27, 11, 5_400), heading: 295, .escort("strike"), .novice, after: 170),
        ],
        sites: []
    ).placed(at: 21.591, 105.474, turned: 205),
    Mission(
        id: "vietnam-vn-3", region: .hanoi, side: .opponent,
        title: Phrase("12월의 밤", "December Night"), date: Phrase("1972년 12월", "December 1972"), place: Phrase("하노이 북쪽", "North of Hanoi"),
        background: Phrase(
            "열하루 밤 동안 B-52가 세 대씩 줄지어 하노이로 들어왔습니다. 밤에 뜰 수 있는 미그 조종사는 열 명 남짓이었습니다.",
            "For eleven nights B-52s came to Hanoi in lines of three. Only ten or so MiG pilots could fly at night."
        ),
        orders: Phrase(
            "10,000m 위를 지나는 B-52 세 대 가운데 한 대를 떨어뜨리십시오. 미그-21 두 대가 함께 들어갑니다. 후미의 기관총 네 정과 호위 팬텀을 조심하십시오.",
            "Shoot down one of the three B-52s passing above 10,000 m. Two MiG-21s go in with you. Beware of the four machine guns in the tail and of the escorting Phantoms."
        ),
        hour: 22,
        goals: [.shootDown(["bombers"], count: 1)],
        flights: [
            lead(Phrase("박마", "Bach Ma"), .opponent, from: Waypoint(-9, -22, 9_300), heading: 150, count: 2),
            flight("support", .support, "mig21", .opponent, count: 2, from: Waypoint(-7, -24, 9_600), heading: 150, .attack("bombers")),
            flight("bombers", .bomber, "b52d", .unitedStates, count: 3, from: Waypoint(-16, -14, 10_400), heading: 130,
                   .route([Waypoint(38, 31, 10_400)], speed: 230)),
            flight("escort", .escort, "f4e", .unitedStates, count: 2, from: Waypoint(-22, -20, 9_600), heading: 130, .escort("bombers"), .novice, after: 170),
        ],
        sites: []
    ).placed(at: 21.317, 105.629),
]
