import simd

/// A real place and what it was called at the time.
public struct NamedPlace: Sendable {
    public let kind: Landmark.Kind
    let phrase: Phrase
    public let latitude: Double
    public let longitude: Double
    /// Thousands who lived in a town in the years of the war, roughly.
    public let people: Double

    init(_ kind: Landmark.Kind, _ korean: String, _ english: String, _ latitude: Double, _ longitude: Double, people: Double = 0) {
        self.kind = kind
        phrase = Phrase(korean, english)
        self.latitude = latitude
        self.longitude = longitude
        self.people = people
    }
}

public extension Region {
    /// What the map names, the most important of each kind first.
    var places: [NamedPlace] {
        func town(_ korean: String, _ english: String, _ latitude: Double, _ longitude: Double, _ people: Double) -> NamedPlace {
            NamedPlace(.town, korean, english, latitude, longitude, people: people)
        }
        func peak(_ korean: String, _ english: String, _ latitude: Double, _ longitude: Double) -> NamedPlace { NamedPlace(.peak, korean, english, latitude, longitude) }
        func island(_ korean: String, _ english: String, _ latitude: Double, _ longitude: Double) -> NamedPlace { NamedPlace(.island, korean, english, latitude, longitude) }
        func bay(_ korean: String, _ english: String, _ latitude: Double, _ longitude: Double) -> NamedPlace { NamedPlace(.bay, korean, english, latitude, longitude) }
        func river(_ korean: String, _ english: String, _ latitude: Double, _ longitude: Double) -> NamedPlace { NamedPlace(.river, korean, english, latitude, longitude) }
        func mouth(_ korean: String, _ english: String, _ latitude: Double, _ longitude: Double) -> NamedPlace { NamedPlace(.riverMouth, korean, english, latitude, longitude) }
        switch self {
        case .normandy:
            return [
                town("캉", "Caen", 49.183, -0.370, 60), town("르아브르", "Le Havre", 49.494, 0.108, 160), town("셰르부르", "Cherbourg", 49.639, -1.616, 39),
                town("생로", "Saint-Lô", 49.116, -1.090, 11), town("바이외", "Bayeux", 49.277, -0.703, 7), town("리지외", "Lisieux", 49.146, 0.226, 15),
                town("팔레즈", "Falaise", 48.893, -0.198, 6), town("알랑송", "Alençon", 48.431, 0.091, 17), town("카랑탕", "Carentan", 49.304, -1.242, 4),
                town("아르장탕", "Argentan", 48.744, -0.020, 7), town("아브랑슈", "Avranches", 48.685, -1.361, 7), town("플레르", "Flers", 48.747, -0.567, 11),
                bay("센만", "Bay of the Seine", 49.56, -0.45), bay("오마하 해변", "Omaha Beach", 49.385, -0.87), bay("유타 해변", "Utah Beach", 49.43, -1.13),
                bay("소드 해변", "Sword Beach", 49.32, -0.30), bay("몽생미셸만", "Mont-Saint-Michel Bay", 48.70, -1.60),
                mouth("센강 하구", "Mouth of the Seine", 49.43, 0.20), river("오른강", "Orne", 48.99, -0.47), river("비르강", "Vire", 49.18, -1.10),
                peak("몽팽송", "Mont Pinçon", 48.972, -0.625), peak("에쿠브 숲", "Forest of Écouves", 48.545, 0.06),
            ]
        case .ardennes:
            return [
                town("바스토뉴", "Bastogne", 50.000, 5.715, 5), town("리에주", "Liège", 50.633, 5.567, 250), town("아헨", "Aachen", 50.776, 6.084, 160),
                town("쾰른", "Cologne", 50.938, 6.957, 770), town("룩셈부르크", "Luxembourg", 49.611, 6.130, 60), town("나뮈르", "Namur", 50.467, 4.867, 32),
                town("트리어", "Trier", 49.757, 6.640, 88), town("본", "Bonn", 50.735, 7.100, 100), town("생비트", "Saint-Vith", 50.281, 6.127, 3),
                town("말메디", "Malmedy", 50.427, 6.027, 5), town("디낭", "Dinant", 50.261, 4.912, 7), town("마스트리흐트", "Maastricht", 50.851, 5.690, 66),
                town("아를롱", "Arlon", 49.684, 5.817, 11), town("스당", "Sedan", 49.702, 4.940, 20),
                peak("보트랑주", "Signal de Botrange", 50.502, 6.093), peak("호에아흐트", "Hohe Acht", 50.388, 7.010),
                peak("바라크드프레튀르", "Baraque de Fraiture", 50.255, 5.735),
                river("뫼즈강", "Meuse", 50.40, 4.88), river("모젤강", "Moselle", 49.88, 6.88), river("라인강", "Rhine", 50.83, 7.03), river("우르트강", "Ourthe", 50.33, 5.50),
            ]
        case .ruhr:
            return [
                town("에센", "Essen", 51.456, 7.012, 650), town("도르트문트", "Dortmund", 51.514, 7.466, 540), town("뒤셀도르프", "Düsseldorf", 51.225, 6.783, 540),
                town("뒤스부르크", "Duisburg", 51.434, 6.763, 430), town("쾰른", "Cologne", 50.938, 6.957, 770), town("뮌스터", "Münster", 51.962, 7.626, 140),
                town("아른험", "Arnhem", 51.985, 5.905, 90), town("네이메헌", "Nijmegen", 51.842, 5.858, 95), town("에인트호번", "Eindhoven", 51.441, 5.478, 110),
                town("펜로", "Venlo", 51.370, 6.170, 40), town("베젤", "Wesel", 51.658, 6.617, 24), town("엔스헤더", "Enschede", 52.221, 6.894, 90),
                town("부퍼탈", "Wuppertal", 51.256, 7.150, 400), town("크레펠트", "Krefeld", 51.333, 6.563, 170), town("마스트리흐트", "Maastricht", 50.851, 5.690, 66),
                river("라인강", "Rhine", 51.76, 6.38), river("마스강", "Maas", 51.53, 6.08), river("리페강", "Lippe", 51.67, 6.98), river("루르강", "Ruhr", 51.42, 7.19),
                peak("노르트헬레", "Nordhelle", 51.148, 7.757),
            ]
        case .harz:
            return [
                town("마그데부르크", "Magdeburg", 52.131, 11.640, 330), town("라이프치히", "Leipzig", 51.340, 12.375, 700), town("할레", "Halle", 51.482, 11.970, 220),
                town("브라운슈바이크", "Brunswick", 52.264, 10.523, 200), town("데사우", "Dessau", 51.836, 12.243, 120), town("힐데스하임", "Hildesheim", 52.151, 9.951, 70),
                town("할버슈타트", "Halberstadt", 51.896, 11.050, 55), town("괴팅겐", "Göttingen", 51.533, 9.935, 50), town("슈텐달", "Stendal", 52.605, 11.859, 30),
                town("노르트하우젠", "Nordhausen", 51.505, 10.791, 42), town("브란덴부르크", "Brandenburg", 52.412, 12.556, 80), town("고슬라어", "Goslar", 51.906, 10.429, 27),
                peak("브로켄산", "Brocken", 51.799, 10.615), peak("키프호이저", "Kyffhäuser", 51.41, 11.09), peak("아우어베르크", "Auerberg", 51.58, 11.01),
                river("엘베강", "Elbe", 52.37, 11.95), river("잘레강", "Saale", 51.80, 11.74), river("하펠강", "Havel", 52.62, 12.27),
            ]
        case .rabaul:
            return [
                town("라바울", "Rabaul", -4.200, 152.175, 5), town("코코포", "Kokopo", -4.345, 152.270, 1), town("나마타나이", "Namatanai", -3.667, 152.433, 1),
                island("뉴브리튼섬", "New Britain", -4.72, 151.95), island("뉴아일랜드섬", "New Ireland", -4.02, 152.75), island("듀크오브요크 제도", "Duke of York Islands", -4.17, 152.46),
                island("와톰섬", "Watom Island", -4.113, 152.083),
                peak("마더산", "The Mother", -4.217, 152.215), peak("시네위트산", "Mount Sinewit", -4.70, 151.97), peak("타론산", "Mount Taron", -4.42, 153.00),
                bay("블랑슈만", "Blanche Bay", -4.262, 152.20), bay("세인트조지 해협", "St George's Channel", -4.45, 152.62), bay("와이드만", "Wide Bay", -5.07, 152.12),
                bay("오픈만", "Open Bay", -4.75, 151.45),
            ]
        case .marianas:
            return [
                island("사이판섬", "Saipan", 15.185, 145.755), island("티니안섬", "Tinian", 15.00, 145.63), island("로타섬", "Rota", 14.155, 145.21),
                island("괌섬", "Guam", 13.55, 144.87), island("아기한섬", "Aguijan", 14.853, 145.553),
                town("가라판", "Garapan", 15.205, 145.717, 13), town("아가냐", "Agana", 13.475, 144.75, 10),
                peak("타포차우산", "Mount Tapochau", 15.186, 145.744), peak("사바나 고원", "Sabana", 14.14, 145.18),
                bay("필리핀해", "Philippine Sea", 14.45, 144.70),
            ]
        case .okinawa:
            return [
                island("오키나와섬", "Okinawa", 26.60, 128.04), island("이에섬", "Ie Shima", 26.718, 127.79), island("도쿠노섬", "Tokunoshima", 27.80, 128.94),
                island("오키노에라부섬", "Okinoerabu", 27.37, 128.57), island("요론섬", "Yoron", 27.04, 128.425), island("이헤야섬", "Iheya", 27.045, 127.97),
                island("이제나섬", "Izena", 26.935, 127.94),
                town("나고", "Nago", 26.592, 127.977, 12), town("나하", "Naha", 26.212, 127.68, 65), town("이시카와", "Ishikawa", 26.43, 127.825, 3),
                peak("요나하산", "Mount Yonaha", 26.717, 128.219), peak("이노카와산", "Mount Inokawa", 27.765, 128.96),
                bay("동중국해", "East China Sea", 27.45, 127.75), bay("긴만", "Kin Bay", 26.42, 127.92),
            ]
        case .leyte:
            return [
                island("레이테섬", "Leyte", 10.80, 124.90), island("사마르섬", "Samar", 11.60, 125.15), island("세부섬", "Cebu", 10.62, 123.90),
                island("보홀섬", "Bohol", 10.02, 124.20), island("빌리란섬", "Biliran", 11.58, 124.47), island("카모테스 제도", "Camotes Islands", 10.66, 124.37),
                town("타클로반", "Tacloban", 11.243, 125.005, 30), town("오르모크", "Ormoc", 11.006, 124.607, 10), town("세부", "Cebu City", 10.295, 123.90, 140),
                town("바이바이", "Baybay", 10.68, 124.80, 6), town("캇발로간", "Catbalogan", 11.775, 124.886, 8), town("둘라그", "Dulag", 10.953, 125.032, 5),
                peak("팡아수간산", "Mount Pangasugan", 10.78, 124.84), peak("빌리란 화산", "Biliran Volcano", 11.523, 124.535),
                bay("레이테만", "Leyte Gulf", 10.85, 125.33), bay("오르모크만", "Ormoc Bay", 10.89, 124.59), bay("카모테스해", "Camotes Sea", 10.45, 124.45),
                bay("카리가라만", "Carigara Bay", 11.40, 124.66),
            ]
        case .kanto:
            return [
                town("도쿄", "Tokyo", 35.690, 139.760, 6_500), town("요코하마", "Yokohama", 35.450, 139.635, 950), town("지바", "Chiba", 35.607, 140.106, 90),
                town("요코스카", "Yokosuka", 35.280, 139.665, 190), town("하치오지", "Hachioji", 35.656, 139.335, 75), town("오다와라", "Odawara", 35.255, 139.155, 50),
                town("누마즈", "Numazu", 35.10, 138.86, 55), town("쓰치우라", "Tsuchiura", 36.08, 140.20, 35), town("조시", "Choshi", 35.735, 140.83, 60),
                town("가와고에", "Kawagoe", 35.92, 139.48, 40),
                peak("후지산", "Mount Fuji", 35.361, 138.730), peak("단자와산", "Mount Tanzawa", 35.486, 139.103), peak("하코네산", "Mount Hakone", 35.233, 139.02),
                peak("아마기산", "Mount Amagi", 34.863, 139.002), peak("미하라산", "Mount Mihara", 34.724, 139.394),
                bay("도쿄만", "Tokyo Bay", 35.52, 139.92), bay("사가미만", "Sagami Bay", 35.15, 139.35), island("이즈오시마섬", "Izu Oshima", 34.735, 139.40),
                river("도네강", "Tone", 35.86, 140.32), river("사가미강", "Sagami", 35.43, 139.37),
            ]
        case .yalu:
            return [
                town("신의주", "Sinuiju", 40.095, 124.395, 118), town("안둥", "Antung", 40.128, 124.380, 200), town("선천", "Sonchon", 39.80, 124.91, 20),
                town("정주", "Chongju", 39.69, 125.21, 15), town("안주", "Anju", 39.62, 125.66, 20), town("구성", "Kusong", 39.98, 125.24, 10),
                town("태천", "Taechon", 39.92, 125.49, 6), town("의주", "Uiju", 40.20, 124.53, 12), town("펑청", "Fengcheng", 40.45, 124.07, 30),
                town("삭주", "Sakchu", 40.39, 125.05, 8), town("남시", "Namsi", 39.92, 124.72, 4),
                river("압록강", "Yalu", 40.27, 124.68), mouth("압록강 하구", "Mouth of the Yalu", 39.855, 124.21), river("청천강", "Chongchon", 39.66, 125.75),
                river("대령강", "Taeryong", 39.80, 125.55),
                peak("천마산", "Mount Chonma", 40.13, 125.05), peak("펑황산", "Mount Fenghuang", 40.41, 124.09), peak("비래봉", "Pirae Peak", 40.38, 125.55),
                island("신미도", "Sinmi-do", 39.56, 124.90), island("대화도", "Taehwa-do", 39.441, 124.605), bay("서한만", "Korea Bay", 39.30, 124.45),
                bay("수풍호", "Supung Reservoir", 40.495, 125.035),
            ]
        case .suwon:
            return [
                town("서울", "Seoul", 37.566, 126.985, 1_450), town("인천", "Inchon", 37.473, 126.630, 265), town("수원", "Suwon", 37.275, 127.010, 52),
                town("개성", "Kaesong", 37.970, 126.555, 88), town("춘천", "Chunchon", 37.880, 127.730, 54), town("원주", "Wonju", 37.345, 127.945, 30),
                town("평택", "Pyongtaek", 36.990, 127.090, 15), town("천안", "Chonan", 36.810, 127.145, 25), town("의정부", "Uijongbu", 37.740, 127.045, 15),
                town("오산", "Osan", 37.150, 127.070, 8),
                river("한강", "Han River", 37.53, 127.02), river("임진강", "Imjin River", 37.93, 126.80), river("북한강", "Pukhan River", 37.68, 127.38),
                river("남한강", "Namhan River", 37.36, 127.60),
                peak("북한산", "Mount Pukhan", 37.659, 126.978), peak("관악산", "Mount Kwanak", 37.445, 126.964), peak("화악산", "Mount Hwaak", 37.995, 127.51),
                peak("용문산", "Mount Yongmun", 37.562, 127.548), peak("치악산", "Mount Chiak", 37.365, 128.055),
                bay("아산만", "Asan Bay", 36.985, 126.79), bay("경기만", "Kyonggi Bay", 37.30, 126.28), island("강화도", "Kanghwa-do", 37.71, 126.43), island("영종도", "Yongjong-do", 37.495, 126.53),
            ]
        case .hanoi:
            return [
                town("하노이", "Hanoi", 21.030, 105.850, 400), town("타이응우옌", "Thai Nguyen", 21.594, 105.848, 60), town("비엣찌", "Viet Tri", 21.320, 105.400, 30),
                town("옌바이", "Yen Bai", 21.720, 104.910, 25), town("호아빈", "Hoa Binh", 20.815, 105.340, 10), town("남딘", "Nam Dinh", 20.420, 106.170, 90),
                town("하이즈엉", "Hai Duong", 20.940, 106.330, 30), town("박장", "Bac Giang", 21.273, 106.194, 20), town("선떠이", "Son Tay", 21.140, 105.505, 15),
                town("푸리", "Phu Ly", 20.540, 105.915, 10),
                peak("땀다오산", "Tam Dao", 21.565, 105.55), peak("바비산", "Ba Vi", 21.06, 105.365),
                river("홍강", "Red River", 21.18, 105.45), river("다강", "Black River", 20.98, 105.33), river("로강", "Lo River", 21.52, 105.28),
                river("꺼우강", "Cau River", 21.25, 106.00),
            ]
        case .thanhHoa:
            return [
                town("타인호아", "Thanh Hoa", 19.807, 105.776, 35), town("하노이", "Hanoi", 21.030, 105.850, 300), town("남딘", "Nam Dinh", 20.420, 106.170, 90),
                town("닌빈", "Ninh Binh", 20.253, 105.975, 15), town("호아빈", "Hoa Binh", 20.815, 105.340, 10), town("푸리", "Phu Ly", 20.540, 105.915, 10),
                town("타이빈", "Thai Binh", 20.447, 106.340, 20),
                river("마강", "Ma River", 20.02, 105.62), mouth("마강 하구", "Mouth of the Ma", 19.78, 105.93), river("홍강", "Red River", 20.55, 106.15),
                river("다이강", "Day River", 20.45, 105.92),
                peak("푸르엉산", "Pu Luong", 20.46, 105.20), bay("통킹만", "Gulf of Tonkin", 19.70, 106.30),
            ]
        }
    }
}
