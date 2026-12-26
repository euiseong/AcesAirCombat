import SkyCore

/// Physical key positions, so the controls work whatever input source is active, Korean included.
enum Key: UInt16 {
    case a = 0, s = 1, d = 2, f = 3, h = 4, g = 5, z = 6, x = 7, v = 9, b = 11
    case c = 8, q = 12, w = 13, e = 14, r = 15, y = 16, t = 17
    case u = 32, i = 34, p = 35, l = 37, k = 40, n = 45, m = 46
    case one = 18, two = 19, three = 20, four = 21
    case enter = 36, tab = 48, space = 49, escape = 53, keypadEnter = 76
    case left = 123, right = 124, down = 125, up = 126
}

/// The key list on the controls page, in the same file as the keys so that they stay in step.
enum ControlGuide {
    struct Group {
        let title: String
        let rows: [(String, String)]
    }

    static func columns(pullIsUpArrow: Bool) -> [[Group]] {
        [
            [
                Group(title: tr("조종", "Flying"), rows: [
                    ("↑  ↓", pullIsUpArrow ? tr("기수 들기 / 내리기", "Nose up / down") : tr("기수 내리기 / 들기", "Nose down / up")), ("←  →", tr("좌우로 기울이기", "Roll left / right")), ("A  D", tr("방향타", "Rudder")),
                    ("W  S", tr("출력 올리기 / 내리기", "Power up / down")), ("Tab", tr("비상 출력 / 후기 연소", "Emergency power / afterburner")),
                    ("N", tr("마우스 조종 켜기 / 끄기 (왼쪽 단추 = 기총)", "Mouse control on / off (left button = guns)")),
                    ("P", tr("자동 조종: 다음 경유점으로", "Autopilot to the next waypoint")),
                ]),
                Group(title: tr("기체", "Aircraft"), rows: [
                    ("F", tr("플랩: 올림, 반, 전부", "Flaps: up, half, full")), ("G", tr("착륙장치", "Landing gear")), ("B", tr("에어브레이크, 땅에서는 바퀴 브레이크", "Airbrake, on the ground wheel brakes")),
                    ("L", tr("제동 낙하산 (있는 기체만)", "Drag chute (if fitted)")), (tr("E 두 번", "E twice"), tr("탈출", "Eject")),
                ]),
            ],
            [
                Group(title: tr("전투", "Combat"), rows: [
                    (tr("스페이스", "Space"), tr("기총 발사", "Fire guns")), (tr("엔터", "Enter"), tr("미사일 발사", "Fire missile")), ("R", tr("미사일 종류 바꾸기", "Change missile type")),
                    ("T", tr("다음 적기를 표적으로", "Target the next enemy")), ("Y", tr("조준선에 가까운 적기를 표적으로", "Target the enemy nearest the sight")),
                    ("Z", tr("편대: 내 표적을 공격", "Wingmen: attack my target")), ("X", tr("편대: 나를 엄호", "Wingmen: cover me")),
                ]),
                Group(title: tr("보기", "Views"), rows: [
                    ("1", tr("조종석. 한 번 더 누르면 실제 / 간이 전환", "Cockpit. Again to switch real / simple")), ("2  3  4", tr("뒤따르기 / 표적 바라보기 / 지나가는 모습", "Chase / look at target / fly-by")),
                    ("Q  U  C", tr("뒤돌아보기 / 계기판 보기 / 확대 (누르는 동안)", "Look back / at the panel / zoom (hold)")), (tr("오른쪽 단추", "Right button"), tr("누른 채 움직여 둘러보기", "Hold and move to look around")),
                    ("M", tr("지도: 작게, 크게, 끄기", "Map: small, large, off")), ("K", tr("다음 경유점 고르기", "Choose the next waypoint")),
                    ("V", tr("시간 4배, 자동 조종 중에는 12배까지", "Time ×4, up to ×12 on autopilot")), ("H", tr("비행 마치기", "End the flight")), ("esc", tr("일시 정지", "Pause")),
                ]),
            ],
        ]
    }
}
