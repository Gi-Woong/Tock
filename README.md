<p align="center"><img src="docs/header.png" alt="Tock — 항상 위에 떠 있는 macOS 디지털 LED 시계" width="100%"></p>

# Tock

항상 모든 창 위에 떠 있는 macOS 디지털 시계.
7-세그먼트 LED 스타일 숫자, 네온 빛 번짐, 전체화면 시계를 지원합니다.

## 기능

- **플로팅 시계**: 모든 창 위·모든 데스크톱(Space)에 표시, 화면 공유·녹화에서 숨기기
- **숫자 스타일**: 7-세그먼트 디지털 / Pretendard
- **테마**: Red LED · Graphite · Paper · Amber
- **표시 옵션**: 초 · 밀리초 · AM/PM(언어별 표기) · 콜론 깜빡임 · 하루 진행률 바
- **13개 언어**: 한국어 · English · 日本語 · 简体中文 · 繁體中文 · Español · Français · Deutsch · Italiano · Português (Brasil) · Русский · हिन्दी · ไทย
  (앱 언어와 날짜 언어를 따로 지정 가능)
- **국가별 시간대**: 30여 개 나라의 시간대 선택, 다른 시간대면 도시 코드(`NYC`, `TYO` …) 표시
- **날짜·요일**: 라틴 문자와 숫자는 14-세그먼트(`MON DEC 14`), 한글·한자·키릴·데바나가리·태국 문자는 일반 서체로 세그먼트와 같은 높이에 맞춰 표시,
  형식 선택(`YYYY/MM/DD`, `MM/DD/YYYY`, `DD/MM/YYYY`, `YYYY-MM-DD`, `YYYY.MM.DD`, `MM/DD`)
- **외관 조절**: 크기 · 불투명도 · 자간 · 꺼진 세그먼트 대비 · 네온 강도
- **전체화면 시계**: 초록 버튼 또는 `⌥⌘F`, `⌘+` / `⌘−` / `⌘0`으로 크기 조절, `Esc`로 복귀

## 조작

| 동작 | 결과 |
| --- | --- |
| 클릭 | 시계 위에 신호등 캡슐 표시 (빨강 숨기기 · 노랑 메뉴 막대로 최소화 · 초록 전체화면) |
| 드래그 | 이동 (화면 모서리에 스냅, `⌘`+드래그는 스냅 없이) |
| 네 모서리·가장자리 드래그 | 크기 조절 (최대 화면 크기) |
| 더블클릭 | 초 표시 토글 |
| 스크롤 / `⌥`+스크롤 | 크기 ±10% / 불투명도 ±10% |
| 우클릭 | 빠른 설정 메뉴 |

전역 단축키: `⌥⌘T` 시계 표시/숨기기 · `⌥⌘S` 초 · `⌥⌘L` 위치 고정(클릭 통과) · `⌥⌘P` 진행률 · `⌥⌘F` 전체화면

## 사용한 기술

| 영역 | 기술 |
| --- | --- |
| 언어 · 빌드 | Swift 5.9, Swift Package Manager, 셸 스크립트로 `.app` 번들 조립 (`iconutil`, `codesign` 애드혹 서명) |
| UI | **SwiftUI** — `Canvas`(세그먼트·네온 직접 그리기), `TimelineView`(초·밀리초 갱신), `Form` 설정 화면 |
| 창 · 시스템 | **AppKit** — `NSPanel`(테두리 없는 항상 위 창, 모든 Space 표시, 화면 공유 제외), `NSStatusItem`(메뉴 막대), `NSHostingView`, `NSTabViewController`(설정 탭), `NSEvent` 모니터·트래킹 영역(드래그·크기 조절·호버) |
| 전역 단축키 | **Carbon** `RegisterEventHotKey` (손쉬운 사용 권한 불필요) |
| 로그인 시 실행 | **ServiceManagement** `SMAppService` |
| 글자 · 아이콘 | **Core Text** — 글리프를 경로로 변환해 Pretendard 숫자와 Framework7 아이콘을 정확한 위치에 그림 |
| 상태 저장 | `ObservableObject` + Combine, `UserDefaults` |
| 디자인 | 기획 · 디자인 시스템 · 하이파이 와이어프레임은 Python으로 생성한 SVG, README 헤더는 실제 앱 화면 코드로 렌더링 |
| 리소스 | [Pretendard](https://github.com/orioncactus/pretendard) 서체, [Framework7 Icons](https://github.com/framework7io/framework7-icons) |

7-세그먼트(시각)·14-세그먼트(날짜) 숫자는 서체가 아니라 다각형·선을 직접 그려서, 획 두께·기울기·꺼진 세그먼트·자간·네온을 자유롭게 조절합니다.

## 빌드

macOS 14 이상, Xcode(Swift 5.9+) 필요.

```sh
./scripts/build-app.sh          # build/Tock.app 과 배포용 dmg·zip 생성 (애드혹 서명)
open build/Tock.app
open build/Tock.app --args --fullscreen   # 전체화면 시계로 바로 시작
```

개발 중에는 `swift build && .build/debug/Tock` 으로도 실행할 수 있습니다.

## 설치

[Releases](https://github.com/Gi-Woong/Tock/releases)에서 `Tock-x.y.z.dmg`를 받아 열고 `Tock.app`을 `Applications` 폴더로 끌어다 놓으세요. (zip도 함께 제공합니다.)
Apple Silicon과 Intel Mac을 모두 지원합니다(macOS 14 이상).

**Windows 10 · 11**: [Tock for Windows 시험판](https://github.com/Gi-Woong/Tock/releases/tag/v0.3.0-windows)에서 zip을 받아 `Tock.exe`를 실행하세요. 소스는 [`windows` 브랜치](https://github.com/Gi-Woong/Tock/tree/windows/windows)에 있습니다.

Apple 공증을 받지 않은 앱이라 처음 열 때 macOS가 실행을 막습니다. 다음 중 하나로 여세요.

- 한 번 실행해 본 뒤 **시스템 설정 › 개인정보 보호 및 보안**에서 "그래도 열기"
- 터미널: `xattr -dr com.apple.quarantine /Applications/Tock.app`

## 라이선스

Tock의 소스 코드는 [MIT License](LICENSE)로 배포됩니다.

함께 포함된 리소스는 각자의 라이선스를 따릅니다.

- 서체: [Pretendard](https://github.com/orioncactus/pretendard) — SIL Open Font License 1.1
- 아이콘: [Framework7 Icons](https://github.com/framework7io/framework7-icons) — MIT License

라이선스 전문은 `Resources/Licenses/`에 있으며 앱 번들에도 함께 들어갑니다.
시계 숫자(7·14-세그먼트)는 서체 파일이 아니라 이 프로젝트에서 직접 그린 도형입니다.
