# 세 전쟁의 하늘 (Skies of Three Wars)

제2차 세계대전, 한국전쟁, 베트남전쟁의 하늘을 나는 macOS용 전투 비행 시뮬레이션 게임입니다.
시대와 진영, 전투기를 고르고 역사 속 전역을 무대로 한 임무를 비행합니다.
Swift와 Metal로 만들었고 외부 라이브러리를 쓰지 않습니다. 기체, 지형, 소리까지 모두 코드로 만들어 냅니다.

> **In English:** An original combat flight simulation for macOS, set in the Second World War, Korea and Vietnam.
> Written in Swift and Metal without third-party packages. The game's text is in Korean only. Free for anyone to use
> under the [MIT License](LICENSE).

![F-4E 조종석과 작은 지도](docs/images/cockpit-f4e.jpg)

| P-51D 조종석 | F4U-1D 착륙 접근 | MiG-21MF 이륙 |
| --- | --- | --- |
| ![P-51D 조종석](docs/images/cockpit-p51d.jpg) | ![F4U-1D 착륙 접근](docs/images/landing-f4u.jpg) | ![MiG-21MF 이륙](docs/images/takeoff-mig21.jpg) |

## 즐길 거리

- **임무 비행:** 네 전역에 걸친 임무 24개. 미국과 상대 진영을 모두 비행할 수 있습니다.
- **바로 교전:** 비슷한 상대와 2 대 2로 바로 싸웁니다.
- **자유 비행:** 적 없이 기체를 익히고 이륙과 착륙을 연습합니다.
- **두 가지 조종석:** 기체마다 계기판을 따로 만든 실제 조종석과, 바깥이 넓게 보이는 간이 조종석이 있습니다. 백미러는 고증에 따라 있는 기체에만 달려 있습니다.
- **지도와 경유점:** `M`으로 지도를 엽니다. 기지, 지형지물, 대공 진지와 경유점이 나오고 적기는 나오지 않습니다.
- **난이도:** 쉬움, 보통, 어려움.

### 전투기 20종

| 전역 | 미국 | 상대 진영 |
| --- | --- | --- |
| 유럽 | P-51D, P-47D | Bf 109G-6, Fw 190D-9 |
| 태평양 | F6F-5, F4U-1D | A6M5, Ki-84 |
| 한국 | F-86F, F-80C, F9F-2 | MiG-15bis, La-11, Yak-9P |
| 베트남 | F-4E, F-8E, F-105D | MiG-17F, MiG-19 (J-6), MiG-21MF |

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
open "build/세 전쟁의 하늘.app"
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
| `P` | 자동 조종: 다음 경유점으로 |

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

비행 기록과 설정은 `~/Library/Application Support/Skies of Three Wars/logbook.json`에 저장됩니다.

## 개발

| 폴더 | 내용 |
| --- | --- |
| `Sources/SkyCore` | 비행 모델, 무기, 조종사, 지형, 임무. 화면이나 소리 없이 돌아갑니다. |
| `Sources/SkySound` | 엔진, 기총, 무전, 음악을 코드로 합성합니다. |
| `Sources/CSkyAtomics` | 소리 처리에 쓰는 작은 C 원자 연산 |
| `Sources/ThreeWars` | 게임 본체: Metal 렌더링, 조종석, 화면 표시, 메뉴 |
| `Sources/CoreCheck`, `Sources/SoundCheck` | 검사 프로그램 |
| `scripts` | 빌드, 검사, 앱 묶기 |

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

## 역사와 고증

임무의 시기와 장소, 등장 기체는 실제 역사를 바탕으로 했지만, 전투의 전개는 게임에 맞게 꾸민 것입니다.
실존 조종사는 등장하지 않습니다. 비행 성능은 공개된 수치에 맞추려 했으나 실제 비행 훈련에 쓸 수 있는 자료는 아닙니다.
기체 이름과 상표의 권리는 각 소유자에게 있으며, 이 프로젝트는 제조사나 군과 관련이 없습니다.

## 라이선스

[MIT 라이선스](LICENSE)입니다. 저작권 표시와 라이선스 문구만 남기면 누구나 자유롭게 쓰고, 고치고, 나누고, 상업적으로도 이용할 수 있습니다.
보증은 없습니다.
