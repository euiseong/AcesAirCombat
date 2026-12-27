# Ace's Air Combat: 맥용 전투 비행 시뮬레이션 게임 (Combat Flight Simulator for Mac)

제2차 세계대전, 한국전쟁, 베트남전쟁의 하늘에서 공중전을 벌이는 무료 오픈소스 macOS용 전투 비행 시뮬레이션 게임입니다.
P-51 머스탱과 Bf 109, F-86 세이버와 미그-15(MiG-15), F-4 팬텀과 미그-21(MiG-21)처럼 같은 하늘에서 맞섰던 전투기 20종 가운데 하나를 고르고,
역사 속 전역을 무대로 한 임무를 비행합니다.

**1991년의 고전 게임 Chuck Yeager's Air Combat(척 예거의 에어 컴뱃)에서 영감을 받았습니다.** 세 전쟁을 한 게임에서 오가며 도그파이트를 즐기던 재미를
요즘 맥에서 되살리려고 만들었습니다. 리메이크나 이식판은 아니며 임무, 기체, 지형, 소리는 모두 새로 만든 것입니다.

지형은 실제 측정 자료로 만들었습니다. 노르망디 해안, 라바울의 화산, 압록강, 하노이 북쪽의 땀다오 산줄기를 실제 모양 그대로 내려다보며 납니다.
Swift와 Metal로 만들었고 외부 라이브러리를 쓰지 않습니다. 기체와 소리는 모두 코드로 만들어 냅니다.

> **In English:** A free, open-source combat flight simulator for Mac, with dogfights of World War II, the Korean War and the
> Vietnam War. **Inspired by Chuck Yeager's Air Combat**, the classic flight sim of 1991; it is a new game, not a remake or a port.
> Fly the P-51 Mustang against the Bf 109, the F-86 Sabre against the MiG-15, or the F-4 Phantom against the MiG-21, over real
> terrain made from published measurements. Written in Swift and Metal for macOS 14 or later, developed on Apple silicon,
> playable in English and Korean. See [In English](#in-english) below.
> Free for anyone to use under the [MIT License](LICENSE); the maps come with [terms of their own](Resources/Maps/SOURCES.md).

![F-4E 팬텀 조종석과 작은 지도 (F-4E Phantom II cockpit in a combat flight simulator for Mac)](docs/images/cockpit-f4e.jpg)

| 라바울: 화산과 심프슨 항 | 압록강과 신의주 | 땀다오 산줄기 |
| --- | --- | --- |
| ![라바울의 화산과 심프슨 항 위를 나는 F4U 콜세어 (F4U Corsair over Rabaul)](docs/images/terrain-rabaul.jpg) | ![압록강과 신의주 위를 나는 F-86 세이버 (F-86 Sabre over the Yalu River)](docs/images/terrain-yalu.jpg) | ![땀다오 산줄기 위를 나는 F-4 팬텀 (F-4 Phantom over North Vietnam)](docs/images/terrain-tamdao.jpg) |

| P-51D 간이 조종석 | F4U-1D 착륙 접근 | MiG-21MF 이륙 |
| --- | --- | --- |
| ![P-51D 머스탱 간이 조종석 (P-51D Mustang cockpit)](docs/images/cockpit-p51d.jpg) | ![F4U-1D 콜세어 착륙 접근 (F4U-1D Corsair landing approach)](docs/images/landing-f4u.jpg) | ![MiG-21MF 이륙 (MiG-21MF taking off)](docs/images/takeoff-mig21.jpg) |

## 즐길 거리

- **임무 비행:** 네 전역에 걸친 임무 24개. 미국과 상대 진영을 모두 비행할 수 있습니다.
- **실제 지형:** 임무의 무대가 된 13개 지역을 200 km 사방씩 실제 높낮이, 해안선, 강, 숲과 농지로 만들었습니다. 지도에는 실제 지명이 나옵니다.
- **바로 교전:** 비슷한 상대와 2 대 2로 바로 싸웁니다.
- **자유 비행:** 적 없이 기체를 익히고 이륙과 착륙을 연습합니다.
- **두 가지 조종석:** 기체마다 계기판을 따로 만든 실제 조종석과, 틀이 가늘고 큰 계기 한 줄만 두어 바깥이 넓게 보이는 간이 조종석이 있습니다. 속도, 고도, 방향, 무장과 연료는 두 조종석 모두 화면에 글자로도 나오고, 간이 조종석에는 나침반 띠와 레이더 화면이 더해집니다. 백미러는 고증에 따라 있는 기체에만 달려 있습니다.
- **구름과 빛:** 입체 구름과 그 그림자, 기체가 스스로에게 드리우는 그림자를 그립니다. 60fps를 지키기 어려우면 구름의 화질을 스스로 낮춥니다. 구름은 그림일 뿐이어서 적의 눈을 가리지는 않습니다.
- **날씨:** 구름 한 점 없는 날부터 흐린 날까지, 출격할 때마다 무작위로 정해집니다. 같은 임무를 다시 해도 하늘이 달라집니다.
- **지도와 경유점:** `M`으로 지도를 엽니다. 기지, 지형지물, 대공 진지와 경유점이 나오고 적기는 나오지 않습니다.
- **난이도:** 쉬움, 보통, 어려움. 보통은 처음 하는 사람도 대부분의 임무를 이길 수 있게 맞췄습니다. 더 노련한 적을 원하면 어려움을 고르십시오.
- **아케이드 모드:** 기총탄, 미사일, 연료가 떨어지지 않고 과녁이 조금 더 넓어집니다. **설정**의 `게임 방식`에서 켭니다.
- **레이더 소리:** 탐지기 신호음과 미사일 경보음을 **설정**의 `레이더 소리`에서 켬, 미사일 경보만, 끔 가운데 고릅니다. 비행 중에도 `esc`를 누르고 바꿀 수 있습니다.
- **한국어와 영어:** 처음에는 macOS의 언어를 따르고, **설정**의 `언어 · Language`에서 바꿀 수 있습니다.

### 전투기 20종

| 전역 | 미국 | 상대 진영 |
| --- | --- | --- |
| 유럽 | P-51D 머스탱, P-47D 썬더볼트 | 메서슈미트 Bf 109G-6, 포케불프 Fw 190D-9 |
| 태평양 | F6F-5 헬캣, F4U-1D 콜세어 | A6M5 제로, Ki-84 하야테 |
| 한국 | F-86F 세이버, F-80C 슈팅스타, F9F-2 팬서 | MiG-15bis, La-11, Yak-9P |
| 베트남 | F-4E 팬텀 II, F-8E 크루세이더, F-105D 썬더치프 | MiG-17F, MiG-19 (J-6), MiG-21MF |

## 설치

내려받을 수 있는 완성된 앱은 아직 없어서, 소스에서 직접 만들어야 합니다.

**필요한 것**

- macOS 14 이상
- Xcode 또는 Command Line Tools (Swift 5.9 이상)

Command Line Tools가 없으면 먼저 설치합니다.

```bash
xcode-select --install
```

소스를 받아 앱으로 묶습니다. 처음 빌드는 M2 맥에서 4분쯤 걸립니다.

```bash
git clone https://github.com/euiseong/AcesAirCombat.git
cd AcesAirCombat
scripts/package.sh
open "build/Ace's Air Combat.app"
```

앱에는 개발자 서명이 없습니다. 직접 만든 맥에서는 바로 열리지만, 다른 맥으로 옮기면 macOS가 실행을 막을 수 있습니다.
개발과 시험은 Apple M2에서만 했고, 인텔 맥에서는 확인하지 못했습니다.

## 조작법

게임 안의 **조작법** 화면에서도 볼 수 있습니다.

| 조종 | |
| --- | --- |
| `↑` `↓` | 기수 내리기 / 들기 (설정에서 반대로 바꿀 수 있음) |
| `←` `→` | 좌우로 기울이기 |
| `A` `D` | 방향타 |
| `W` `S` | 출력 올리기 / 내리기 |
| `Tab` | 비상 출력 / 후기 연소 |
| `N` | 마우스 조종 켜기 / 끄기 (왼쪽 단추는 기총) |
| `P` | 자동 조종: 다음 경유점으로, 호위 임무에서는 지킬 편대를 따라 |

| 기체 | |
| --- | --- |
| `F` | 플랩: 올림, 반, 전부 |
| `G` | 착륙장치 |
| `B` | 에어브레이크, 땅에서는 바퀴 브레이크 |
| `L` | 제동 낙하산 (있는 기체만) |
| `E` 두 번 | 탈출 |

| 전투 | |
| --- | --- |
| `스페이스` | 기총 발사 |
| `엔터` | 미사일 발사 |
| `R` | 미사일 종류 바꾸기 |
| `T` | 다음 적기를 표적으로 |
| `Y` | 조준선에 가까운 적기를 표적으로 |
| `Z` | 편대: 내 표적을 공격 |
| `X` | 편대: 나를 엄호 |

| 보기 | |
| --- | --- |
| `1` | 조종석. 한 번 더 누르면 실제 / 간이 전환 |
| `2` `3` `4` | 뒤따르기 / 표적 바라보기 / 지나가는 모습 |
| `Q` `U` `C` | 뒤돌아보기 / 계기판 보기 / 확대 (누르는 동안) |
| 오른쪽 단추 | 누른 채 움직여 둘러보기 |
| `M` | 지도: 작게, 크게, 끄기 |
| `K` | 다음 경유점 고르기 |
| `V` | 시간 4배, 자동 조종 중에는 12배까지 |
| `H` | 비행 마치기 |
| `esc` | 일시 정지 |

**선회할 때:** 조종간을 끝까지 당겼는데 더 돌지 않으면 날개나 조종간이 한계에 닿은 것입니다. 화면이 떨리고, 조종석에서는 G 수치가 주황색으로 바뀝니다.
느리면 `Tab`이나 하강으로 속도를 얻고, 너무 빨라 조종간이 무거우면 출력을 줄이십시오. 쉬움과 보통 난이도에서는 이유를 화면에 알려 줍니다.

**이륙해서 가는 임무:** 편대와 호위할 폭격기는 집결점에서 기다립니다. 집결점에 닿고 그 고도까지 올라가야 임무가 시작되므로, 늦게 도착해도
그 사이에 잃지 않습니다. 적기가 호위 대상에 다가오면 무전으로 방향을 알리고, 빠르게 흐르던 시간은 원래대로 돌아옵니다.
요격할 편대가 이미 지나갔으면 관제가 방향과 거리를 알리고 요격점을 새로 정해 줍니다.

**임무와 전투기:** 어느 전투기로든 그 전역의 모든 임무에 나갈 수 있고, 어느 조합이든 이길 만합니다. 일곱 임무에서는 지원기가 함께 나섭니다.

**아케이드 모드:** 플레이어의 기체에만 적용되고, 다음 출격부터 바뀝니다. 기총탄은 적기를 1 m 안쪽으로 비껴가도 맞은 것으로 치고,
미사일이 표적을 잡는 원도 넓어집니다(열추적 미사일은 1.75배). 난이도와 따로 고를 수 있으며, 이 모드로 비행한 임무는 비행 기록에 `아케이드`로 표시됩니다.

비행 기록과 설정은 `~/Library/Application Support/Ace's Air Combat/logbook.json`에 저장됩니다.
이 게임의 전 이름인 `Skies of Three Wars` 폴더에 기록이 있으면 처음 한 번 읽어서 이어 가고, 그 파일은 그대로 둡니다.

## 개발

| 폴더 | 내용 |
| --- | --- |
| `Sources/SkyCore` | 비행 모델, 무기, 조종사, 지형, 임무. 화면이나 소리 없이 돌아갑니다. |
| `Sources/SkySound` | 엔진, 기총, 무전, 음악을 코드로 합성합니다. |
| `Sources/CSkyAtomics` | 소리 처리에 쓰는 작은 C 원자 연산 |
| `Sources/ThreeWars` | 게임 본체: Metal 렌더링, 조종석, 화면 표시, 메뉴 |
| `Sources/CoreCheck`, `Sources/SoundCheck` | 검사 프로그램 |
| `Sources/MapMaker` | 측정 자료로 `Resources/Maps`의 지도를 만드는 도구. 앱에는 들어가지 않습니다. |
| `Resources/Maps` | 13개 지역의 지도 (약 60 MB)와 출처 |
| `scripts` | 빌드, 검사, 앱 묶기, 지도 만들기 |

빌드만 할 때:

```bash
scripts/build.sh
```

빌드한 뒤 검사를 돌릴 때:

```bash
scripts/check.sh
```

소리 검사는 따로 돌립니다.

```bash
.build/release/SoundCheck
```

임무의 난이도를 고쳤을 때는 컴퓨터 조종사가 기체마다 다섯 번씩 비행한 승률을 볼 수 있습니다. 처음 하는 사람, 보통, 숙련된 조종사의 순서로 나옵니다.
어떤 기체가 한 임무에서 크게 불리해졌으면 `Sources/SkyCore/MissionFit.swift`에 이유와 함께 적으십시오. 고르는 화면에 노란색으로 표시되고, 여기서는 이름 뒤에 `!`가 붙습니다.

```bash
.build/release/CoreCheck balance 5
```

완성된 지도가 저장소에 들어 있으므로 지도를 따로 만들 필요는 없습니다. `Sources/MapMaker`를 고쳤을 때만 다시 만듭니다.
처음에는 측정 자료 약 520 MB를 `.build/terrain`에 내려받고, 그다음 M2 맥에서 2~3분 걸립니다. Python 3이 필요합니다.

```bash
scripts/make-maps.sh
```

## 지형

| 전역 | 지역 |
| --- | --- |
| 유럽 | 노르망디, 아르덴, 루르와 네덜란드 국경, 하르츠와 마그데부르크 |
| 태평양 | 라바울, 마리아나, 오키나와, 레이테, 간토 |
| 한국 | 압록강과 평안북도, 수원과 서울 |
| 베트남 | 하노이와 홍강, 타인호아 |

**실제인 것:** 땅의 높낮이, 해안선, 큰 강과 호수, 숲과 농지가 있는 자리, 산과 섬과 도시의 위치와 이름.
임무는 역사 속 그 장소 위에서 벌어집니다. 압록강 철교, 타인호아의 함종교, 레마겐 철교 같은 다리도 제자리에 있습니다.

**어림잡은 것:** 측정은 2010년대 이후의 것이라, 전쟁 뒤에 생긴 저수지, 간척지, 노천 광산은 걷어 내고 도시는 당시 인구에 맞게 줄였습니다.
작은 강은 땅의 높낮이로 계산했고, 길은 마을 사이를 잇도록 게임에서 그렸습니다. 측정 간격이 약 90 m라서 뾰족한 봉우리는 실제보다 조금 낮습니다.

**가상인 것:** 실제 기지가 지도 밖에 있던 네 지역(하르츠, 라바울, 압록강, 하노이)에서는 미군이 `전방 기지(가상)`에서 뜹니다. 실제로는 없던 비행장입니다.
나머지 비행장은 실제 이름과 위치를 따랐지만, 활주로 모양과 방향은 게임에 맞춘 것입니다. 항공모함은 나오지 않아서, 1944년 6월 마리아나 임무에서도
당시 항공모함에서 떴던 전투기가 사이판의 이즐리 비행장을 씁니다.

## 역사와 고증

임무의 시기와 장소, 등장 기체는 실제 역사를 바탕으로 했지만, 전투의 전개는 게임에 맞게 꾸민 것입니다.
실존 조종사는 등장하지 않습니다. 비행 성능은 공개된 수치에 맞추려 했으나 실제 비행 훈련에 쓸 수 있는 자료는 아닙니다.
기체 이름과 상표의 권리는 각 소유자에게 있으며, 이 프로젝트는 제조사나 군과 관련이 없습니다.
Chuck Yeager's Air Combat은 Electronic Arts가 1991년에 낸 게임입니다. 이 프로젝트는 Electronic Arts나 척 예거 측과 관련이 없고,
그 게임의 코드, 그림, 소리, 임무를 쓰지 않습니다.

## 자주 묻는 질문

### Chuck Yeager's Air Combat의 맥 버전인가요?

아닙니다. 그 게임에서 영감을 받은 새 게임입니다. 제2차 세계대전, 한국전쟁, 베트남전쟁의 공중전을 한 게임에서 즐긴다는 점이 닮았습니다.

### M1, M2 같은 애플 실리콘 맥에서 돌아가나요?

애플 실리콘인 M2 맥에서 만들고 시험했습니다. macOS 14 이상이 필요합니다. 다른 맥에서는 아직 시험하지 못했습니다.

### 무료인가요?

예. 광고나 결제가 없는 무료 오픈소스 게임입니다. 소스는 [MIT 라이선스](#라이선스)로 누구나 쓸 수 있습니다.

### 조이스틱이 있어야 하나요?

키보드만으로 할 수 있고 마우스 조종도 있습니다. 조이스틱과 게임 컨트롤러는 아직 지원하지 않습니다.

### 윈도우에서도 되나요?

macOS 전용입니다. 화면을 애플의 Metal로 그리기 때문입니다.

## In English

Choose an era, a side and a fighter, then fly missions set in the campaigns of history: Europe and the Pacific in 1944–45,
Korea in 1950–53, Vietnam in 1965–72. There are 24 missions and 20 fighters, a quick two-against-two fight, and free flight
for practicing take-offs and landings. Every aircraft has a cockpit of its own, and a simpler one with slim frames and
one row of large instruments that shows more of the sky. Speed, height, heading, guns and fuel are also written on the picture
in both. The weather is drawn by lot for every sortie, from a sky without a cloud to a dull day. Clouds are only a picture:
they do not hide you from the enemy. Where 60 frames per second cannot be held, the game draws them more simply by itself.

| Theater | United States | Opponents |
| --- | --- | --- |
| Europe | P-51D Mustang, P-47D Thunderbolt | Messerschmitt Bf 109G-6, Focke-Wulf Fw 190D-9 |
| Pacific | F6F-5 Hellcat, F4U-1D Corsair | A6M5 Zero, Ki-84 Hayate |
| Korea | F-86F Sabre, F-80C Shooting Star, F9F-2 Panther | MiG-15bis, La-11, Yak-9P |
| Vietnam | F-4E Phantom II, F-8E Crusader, F-105D Thunderchief | MiG-17F, MiG-19 (J-6), MiG-21MF |

The game follows the language of macOS: Korean where that comes before English in the system's list, English otherwise.
**Settings → 언어 · Language** changes it at any time.

The missions take place over 13 real regions, 200 km across each, from Normandy to the Red River. Heights, coasts, large
rivers, woods and farmland come from published measurements, and the maps carry the real names. Reservoirs, filled land and
suburbs newer than the wars have been taken away by estimate, small rivers are worked out from the heights, and the roads are
drawn for the game. Where the real American bases lay beyond the edge of the map (Harz, Rabaul, Yalu, Hanoi) there is a
`Forward base (fictional)` that never existed. There are no carriers: in the Marianas the fighters use Isely Field on Saipan.

There is no ready-made download yet. With macOS 14 or later and Xcode or the Command Line Tools (Swift 5.9 or later):

```bash
git clone https://github.com/euiseong/AcesAirCombat.git
cd AcesAirCombat
scripts/package.sh
open "build/Ace's Air Combat.app"
```

The first build takes about four minutes on an M2 Mac. The app carries no developer's signature, so macOS may refuse to open
it on another Mac than the one it was built on. It has been tested on an Apple M2 only, not on Intel Macs.

To begin with: arrow keys fly, `W` `S` set the power, `Space` fires the guns, `Enter` a missile, `T` picks a target, `M` opens
the map, `P` is the autopilot, `H` ends the flight, and `esc` pauses. All keys are listed under **Controls** in the game.

If you take off from the runway, your flight and the bombers wait at the assembly point. The mission begins when you reach it at
their height, so nobody is lost while you are on the way. If a formation you are to stop has already passed the intercept point,
ground control tells you which way it went and sets a new one.

There are three difficulties. Normal is meant to let a newcomer win most of the missions, Hard sends more experienced opponents.

Every fighter may fly every mission of its theater, and can win it. In seven missions more friendly fighters go in with you.

When the stick is all the way back and the aircraft will not turn any harder, the wing or the stick has reached its limit:
the view shakes, and in both cockpits the G figure turns orange. If you are slow, press `Tab` or dive for speed. If you
are so fast that the stick is heavy, reduce power.

**Settings → Mode** switches to **Arcade**: rounds, missiles and fuel never run out, and targets are a little wider. Rounds that pass
within a metre of an enemy count as hits, and missiles lock on further off the nose, heat seekers 1.75 times as far. It helps the player's aircraft only,
works with every difficulty, and starts with the next flight.

**Settings → Radar sound** turns the tones of the missile seeker and the radar warning on or off, or leaves only the alarm for a
missile on its way to you. Press `esc` to change it during a flight.

Times, places and aircraft types follow history, but the course of each fight is made up for the game, and no real pilots
appear. Aircraft names and trademarks belong to their owners. This project has no connection with any manufacturer or force.

### Questions

#### Is this Chuck Yeager's Air Combat for Mac?

No. It is a new game inspired by it, and like that classic it brings the air combat of World War II, Korea and Vietnam together
in one flight sim. Chuck Yeager's Air Combat was published by Electronic Arts in 1991. This project has no connection with
Electronic Arts or with Chuck Yeager's estate, and uses none of the original's code, pictures, sounds or missions.

#### Does it run on Apple silicon Macs such as the M1 and M2?

It is developed and tested on an Apple M2 and needs macOS 14 or later. It has not been tried on other Macs yet.

#### Is it free?

Yes: free and open source under the MIT License, without advertisements or purchases.

#### Do I need a joystick?

No. The keyboard is enough, and there is mouse control. Joysticks and game controllers are not supported yet.

#### Is there a Windows version?

No, it is for macOS only, because it draws with Apple's Metal.

## 라이선스

코드는 [MIT 라이선스](LICENSE)입니다. 저작권 표시와 라이선스 문구만 남기면 누구나 자유롭게 쓰고, 고치고, 나누고, 상업적으로도 이용할 수 있습니다.
보증은 없습니다.

`Resources/Maps`의 지도에는 원래 측정 자료의 조건이 따로 붙습니다. 역시 누구나 무료로 쓰고 고치고 나눌 수 있지만,
지도를 나누어 줄 때는 아래 문구를 함께 전해야 합니다. 자세한 내용은 [Resources/Maps/SOURCES.md](Resources/Maps/SOURCES.md)에 있습니다.

The code is under the MIT License. The maps in `Resources/Maps` are free to use, change and pass on as well, but only
together with these notices:

- Heights and water: produced using Copernicus WorldDEM-90 © DLR e.V. 2010-2014 and © Airbus Defence and Space GmbH 2014-2018
  provided under COPERNICUS by the European Union and ESA; all rights reserved.
- The organisations in charge of the Copernicus programme by law or by delegation do not incur any liability for any use of
  the Copernicus WorldDEM-90.
- Woods, fields and towns: © ESA WorldCover project / Contains modified Copernicus Sentinel data (2021) processed by ESA
  WorldCover consortium. Zanaga, D., et al. (2022), [ESA WorldCover 10 m 2021 v200](https://doi.org/10.5281/zenodo.7254221),
  [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Changed for this game.
