<p align="center"><img src="docs/header.png" alt="Tock — 항상 모든 창 위에 떠 있는 macOS · Windows 디지털 LED 시계. 7-세그먼트 숫자와 네온 빛, 날짜와 하루 진행률, 위쪽에 신호등 캡슐과 빠른 메뉴" width="100%"></p>

# Tock

항상 모든 창 위에 떠 있는 **macOS · Windows** 디지털 시계.
7-세그먼트 LED 스타일 숫자, 네온 빛 번짐, 타이머와 스톱워치, 전체화면 시계를 지원합니다.

| | macOS | Windows |
| --- | --- | --- |
| 지원 | macOS 14 이상 (Apple Silicon · Intel) | Windows 10 · 11 |
| 받기 | [최신 릴리스](https://github.com/Gi-Woong/Tock/releases/latest)의 `.dmg` | [최신 릴리스](https://github.com/Gi-Woong/Tock/releases/latest)의 `-windows.zip` (시험판) |
| 소스 | [`Sources/Tock`](Sources/Tock) (Swift · SwiftUI) | [`windows`](windows) 폴더 (C# · WPF) |

## 기능

- **플로팅 시계**: 모든 창 위에 표시, 화면 공유·녹화·캡처에서 숨기기
- **타이머 · 스톱워치**: 시계 자리에서 모드만 바꿔 사용 ([자세히](#타이머와-스톱워치))
- **일정**: 시계 아래에 한 문장으로 적으면 다음 일정과 남은 시간을 표시 ([자세히](#일정))
- **숫자 스타일**: 7-세그먼트 디지털 / Pretendard
- **테마**: Red LED · Graphite · Paper · Amber
- **표시 옵션**: 초 · 밀리초 · AM/PM(언어별 표기) · 콜론 깜빡임 · 하루 진행률 바
- **13개 언어**: 한국어 · English · 日本語 · 简体中文 · 繁體中文 · Español · Français · Deutsch · Italiano · Português (Brasil) · Русский · हिन्दी · ไทย
  (앱 언어와 날짜 언어를 따로 지정 가능)
- **국가별 시간대**: 30여 개 나라의 시간대 선택, 다른 시간대면 도시 코드(`NYC`, `TYO` …) 표시
- **날짜·요일**: 라틴 문자와 숫자는 14-세그먼트(`MON DEC 14`), 한글·한자·키릴·데바나가리·태국 문자는 일반 서체로 세그먼트와 같은 높이에 맞춰 표시,
  형식 선택(`YYYY/MM/DD`, `MM/DD/YYYY`, `DD/MM/YYYY`, `YYYY-MM-DD`, `YYYY.MM.DD`, `MM/DD`)
- **외관 조절**: 크기 · 불투명도 · 자간 · 꺼진 세그먼트 대비 · 네온 강도
- **전체화면 시계**: 초록 버튼 또는 단축키, 크기 조절 후 `Esc`로 복귀

플랫폼별 차이:

- **macOS**: 메뉴 막대 아이콘, 모든 데스크톱(Space)에 표시, 처음 실행할 때 안내 화면
- **Windows**: 트레이 아이콘(최소화하면 아이콘에 시각 표시). 모든 데스크톱에 표시하는 기능은 없습니다.
  타이머 알림에 버튼이 없어 "1분 더"는 우클릭 메뉴에서 고르고, 캘린더 가져오기는 없습니다.

## 타이머와 스톱워치

<p align="center"><img src="docs/timer.png" alt="왼쪽은 18분 42초 남은 타이머: 종료 시각 18:58과 남은 양 막대, 막대 위의 미리 알림 표시. 오른쪽은 12분 34초 32에서 멈춘 스톱워치와 LAP 네 개: 가장 빠른 LAP은 초록 ▲, 가장 느린 LAP은 분홍 ▼" width="100%"></p>

모드는 우클릭 메뉴나 `⌥⌘M`(Windows `Ctrl+Alt+M`)으로 바꿉니다.

**타이머**

- 시간을 직접 입력하거나 프리셋에서 고릅니다.

  | 입력 | 뜻 |
  | --- | --- |
  | `5` | 5분 |
  | `1:30` | 1분 30초 |
  | `1:24:37` | 1시간 24분 37초 |
  | `1h30` · `1시간 30분` | 1시간 30분 |
  | `2d3h` | 2일 3시간 |

- 일·시간·분·초까지 표시하고, 밀리초는 설정에서 켤 수 있습니다.
- 종료 몇 분 전에 미리 알리고, 끝나면 소리·배너·깜빡임으로 알립니다. 1분이 넘으면 초과한 시간을 표시합니다.
- 소리의 종류와 크기(0–100%)는 설정의 타이머 탭에서 정합니다. "시스템 기본" 소리는 시스템의 알림 음량을 따릅니다.
- 메뉴 막대나 트레이 아이콘에 남은 시간이 나옵니다.

**스톱워치**

- 1/100초까지 재고, LAP 목록이 시계 아래에 시계와 같은 폭으로 붙습니다. 많으면 스크롤하고, 누르면 전체를 복사합니다.
- LAP이 3개 이상이면 가장 빠른 LAP에 ▲, 가장 느린 LAP에 ▼를 표시합니다.

## 일정

시계 아래 입력란에 시각과 이름을 적고 `Enter`를 누르면 추가됩니다.

| 입력 | 뜻 |
| --- | --- |
| `오후 3시에 선우와 회의` | 오늘 15:00, 이미 지났으면 내일 |
| `내일 모레 10시 치과` | 모레 10:00 |
| `다음 주 화요일 3시부터 5시까지 워크숍` | 15:00–17:00 |
| `30분 뒤 통화` | 지금부터 30분 뒤 |
| `12/20 9:30 회의` · `2026-12-20 9:30 회의` | 12월 20일 9:30 |
| `Lunch with Sam next Friday at noon` | 다음 주 금요일 12:00 |

- 적는 동안 날짜 · 시각 · 이름을 캡슐로 제안합니다. `Tab`을 누르면 첫 번째 제안이 들어갑니다. 오전/오후를 안 적으면 반대쪽 시각도 함께 제안합니다.
- 적는 동안 `⌘+` / `⌘−`(Windows `Ctrl +` / `Ctrl −`)로 입력란과 목록의 글자 크기를 바꾸고, `⌘0`으로 되돌립니다.
- 오른쪽 화살표를 누르면 오늘과 이후의 일정이 펼쳐집니다. 줄을 누르면 수정하고, `✕`로 지우면 5초 동안 되돌릴 수 있습니다.
- 24시간 안에 시작하는 일정과 진행 중인 일정의 남은 시간이 시계에 나옵니다. `1:32` 형식과 초 표시는 설정의 일정 탭에서 고릅니다.
- **macOS**: Mac 캘린더(추가해 둔 Google 계정 포함)의 일정도 함께 볼 수 있습니다. 누르면 캘린더 앱에서 열립니다.
- 문장은 기기 안에서만 읽고 다른 곳으로 보내지 않습니다. 문장 입력은 한국어와 영어를 지원하고, 다른 언어에서는 `16:00 이름` 같은 형식으로 적습니다. 반복 일정은 아직 지원하지 않습니다.

## 조작

| 동작 | 결과 |
| --- | --- |
| 클릭 | 시계 위 한 줄에 신호등 캡슐(왼쪽)과 빠른 메뉴(오른쪽) 표시 — 빨강 숨기기 · 노랑 메뉴 막대/트레이로 최소화 · 초록 전체화면 |
| 드래그 | 이동 (화면 가장자리에 붙음, macOS는 `⌘`, Windows는 `Ctrl`을 누르면 붙지 않음) |
| 화면 옆으로 던지기 (또는 절반 넘게 밀어 넣기) | 시계를 숨기고 화면 끝에 손잡이만 남김 — 손잡이를 누르거나 안쪽으로 당기면 다시 나옴 |
| 네 모서리·가장자리 드래그 | 크기 조절 (최대 화면 크기) |
| 더블클릭 | 시계는 초 표시 켜기/끄기, 타이머와 스톱워치는 시작/일시 정지 |
| 스크롤 / `⌥`(Windows `Alt`)+스크롤 | 크기 ±10% / 불투명도 ±10% |
| 우클릭 | 빠른 설정 메뉴 |
| 잠근 시계의 자물쇠 두 번 클릭 | 잠금 해제 |

| 전역 단축키 | macOS | Windows |
| --- | --- | --- |
| 시계 표시/숨기기 | `⌥⌘T` | `Ctrl+Alt+T` |
| 초 | `⌥⌘S` | `Ctrl+Alt+S` |
| 위치 고정 (클릭 통과) | `⌥⌘L` | `Ctrl+Alt+L` |
| 하루 진행률 | `⌥⌘P` | `Ctrl+Alt+P` |
| 전체화면 | `⌥⌘F` | `Ctrl+Alt+F` |
| 모드 바꾸기 (시계 · 타이머 · 스톱워치) | `⌥⌘M` | `Ctrl+Alt+M` |
| 시작 / 일시 정지 | `⌥⌘G` | `Ctrl+Alt+G` |
| LAP / 초기화 / 알림 끄기 | `⌥⌘E` | `Ctrl+Alt+E` |
| 전체화면 크기 조절 | `⌘+` / `⌘−` / `⌘0` | `Ctrl +` / `Ctrl −` / `Ctrl 0` |

Windows에서 `Ctrl+Alt`(AltGr)로 글자를 입력하는 자판이면 그 키만 `Ctrl+Alt+Shift`로 바뀝니다.

## 사용한 기술

**macOS**

| 영역 | 기술 |
| --- | --- |
| 언어 · 빌드 | Swift 5.9, Swift Package Manager, 셸 스크립트로 `.app` 번들과 dmg 조립 (`iconutil`, `codesign` 애드혹 서명, `hdiutil`) |
| UI | **SwiftUI** — `Canvas`(세그먼트·네온 직접 그리기), `TimelineView`(초·밀리초 갱신), `Form` 설정 화면 |
| 창 · 시스템 | **AppKit** — `NSPanel`(테두리 없는 항상 위 창, 모든 Space 표시, 화면 공유 제외), `NSStatusItem`(메뉴 막대), `NSHostingView`, `NSTabViewController`(설정 탭), `NSEvent` 모니터·트래킹 영역(드래그·크기 조절·호버) |
| 전역 단축키 | **Carbon** `RegisterEventHotKey` (손쉬운 사용 권한 불필요) |
| 타이머 알림 | **UserNotifications** (배너와 끄기 · 1분 더 버튼) |
| 캘린더 | **EventKit** (읽기만) |
| 로그인 시 실행 | **ServiceManagement** `SMAppService` |
| 글자 · 아이콘 | **Core Text** — 글리프를 경로로 변환해 Pretendard 숫자와 Framework7 아이콘을 정확한 위치에 그림 |
| 상태 저장 | `ObservableObject` + Combine, `UserDefaults` |

**Windows**

| 영역 | 기술 |
| --- | --- |
| 언어 · 빌드 | C#, **.NET Framework 4.8** (Windows 10·11 기본 포함, 런타임 설치 없이 exe 하나), .NET SDK로 맥에서도 빌드 |
| UI | **WPF** — XAML 없이 코드로 구성, `DrawingContext`로 세그먼트 그리기, `BlurEffect` + `BitmapCache`로 네온 |
| 창 · 시스템 | Win32 — 클릭 통과·포커스 없는 창, `SetWindowDisplayAffinity`(화면 캡처 제외), `RegisterHotKey`, 트레이 아이콘(`NotifyIcon`) |
| 검증 | GitHub Actions의 Windows에서 13개 언어 화면 렌더링 검사와 실제 클릭·드래그·단축키 조작 |

**공통**

| 영역 | 기술 |
| --- | --- |
| 공유 데이터 | 번역·국가 이름·아이콘을 맥 소스에서 추출해 윈도우 버전이 그대로 사용 (`scripts/windows-data.swift`) |
| 디자인 | 기획 · 디자인 시스템 · 하이파이 와이어프레임은 Python으로 생성한 SVG, README 헤더는 실제 앱 화면 코드로 렌더링 |
| 리소스 | [Pretendard](https://github.com/orioncactus/pretendard) 서체, [Framework7 Icons](https://github.com/framework7io/framework7-icons) |

7-세그먼트(시각)·14-세그먼트(날짜) 숫자는 서체가 아니라 다각형·선을 직접 그려서, 획 두께·기울기·꺼진 세그먼트·자간·네온을 자유롭게 조절합니다.

## 설치

### macOS

[최신 릴리스](https://github.com/Gi-Woong/Tock/releases/latest)에서 `Tock-x.y.z.dmg`를 받아 열고 `Tock.app`을 `Applications` 폴더로 끌어다 놓으세요. (zip도 함께 제공합니다.)

Apple 공증을 받지 않은 앱이라 처음 열 때 macOS가 실행을 막습니다. 다음 중 하나로 여세요.

- 한 번 실행해 본 뒤 **시스템 설정 › 개인정보 보호 및 보안**에서 "그래도 열기"
- 터미널: `xattr -dr com.apple.quarantine /Applications/Tock.app`

### Windows (시험판)

[최신 릴리스](https://github.com/Gi-Woong/Tock/releases/latest)에서 `Tock-x.y.z-windows.zip`을 받아 풀고 `Tock.exe`를 실행하세요.

- 코드 서명이 없어 SmartScreen 경고가 나오면 **추가 정보 › 실행**을 누르세요.
- 실행 중에 `Tock.exe`를 다시 실행하면 설정 창이 열립니다. 설정은 `%APPDATA%\Tock\settings.ini`에 저장됩니다.

## 빌드

### macOS

macOS 14 이상, Xcode(Swift 5.9+) 필요.

```sh
./scripts/build-app.sh          # build/app.noindex/Tock.app 과 배포용 dmg·zip 생성 (애드혹 서명)
open build/app.noindex/Tock.app
open build/app.noindex/Tock.app --args --fullscreen   # 전체화면 시계로 바로 시작
```

개발 중에는 `swift build && .build/debug/Tock` 으로도 실행할 수 있습니다.

### Windows

[`windows`](windows) 폴더를 .NET SDK로 빌드합니다(Windows · macOS 모두 가능).

```sh
dotnet build windows/Tock.csproj -c Release
```

## 라이선스

Tock의 소스 코드는 [MIT License](LICENSE)로 배포됩니다.

함께 포함된 리소스는 각자의 라이선스를 따릅니다.

- 서체: [Pretendard](https://github.com/orioncactus/pretendard) — SIL Open Font License 1.1
- 아이콘: [Framework7 Icons](https://github.com/framework7io/framework7-icons) — MIT License

라이선스 전문은 `Resources/Licenses/`에 있으며 맥 앱 번들과 윈도우 zip에도 함께 들어갑니다.
시계 숫자(7·14-세그먼트)는 서체 파일이 아니라 이 프로젝트에서 직접 그린 도형입니다.
