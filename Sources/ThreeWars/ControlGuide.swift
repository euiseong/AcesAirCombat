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
                Group(title: "조종", rows: [
                    ("↑  ↓", pullIsUpArrow ? "기수 들기 / 내리기" : "기수 내리기 / 들기"), ("←  →", "좌우로 기울이기"), ("A  D", "방향타"),
                    ("W  S", "출력 올리기 / 내리기"), ("Tab", "비상 출력 / 후기 연소"),
                    ("N", "마우스 조종 켜기 / 끄기 (왼쪽 단추 = 기총)"),
                    ("P", "자동 조종: 다음 경유점으로"),
                ]),
                Group(title: "기체", rows: [
                    ("F", "플랩: 올림, 반, 전부"), ("G", "착륙장치"), ("B", "에어브레이크, 땅에서는 바퀴 브레이크"),
                    ("L", "제동 낙하산 (있는 기체만)"), ("E 두 번", "탈출"),
                ]),
            ],
            [
                Group(title: "전투", rows: [
                    ("스페이스", "기총 발사"), ("엔터", "미사일 발사"), ("R", "미사일 종류 바꾸기"),
                    ("T", "다음 적기를 표적으로"), ("Y", "조준선에 가까운 적기를 표적으로"),
                    ("Z", "편대: 내 표적을 공격"), ("X", "편대: 나를 엄호"),
                ]),
                Group(title: "보기", rows: [
                    ("1", "조종석. 한 번 더 누르면 실제 / 간이 전환"), ("2  3  4", "뒤따르기 / 표적 바라보기 / 지나가는 모습"),
                    ("Q  U  C", "뒤돌아보기 / 계기판 보기 / 확대 (누르는 동안)"), ("오른쪽 단추", "누른 채 움직여 둘러보기"),
                    ("M", "지도: 작게, 크게, 끄기"), ("K", "다음 경유점 고르기"),
                    ("V", "시간 4배, 자동 조종 중에는 12배까지"), ("H", "비행 마치기"), ("esc", "일시 정지"),
                ]),
            ],
        ]
    }
}
