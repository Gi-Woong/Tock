# Tock

항상 모든 창 위에 떠 있는 macOS 디지털 시계.
7-세그먼트 LED 스타일 숫자, 네온 빛 번짐, 전체화면 시계를 지원합니다.

## 기능

- **플로팅 시계**: 모든 창 위·모든 데스크톱(Space)에 표시, 화면 공유·녹화에서 숨기기
- **숫자 스타일**: 7-세그먼트 디지털 / Pretendard
- **테마**: Red LED · Graphite · Paper · Amber
- **표시 옵션**: 초 · 밀리초 · AM/PM(오전/오후) · 콜론 깜빡임 · 하루 진행률 바
- **날짜·요일**: 14-세그먼트 영문(`MON DEC 14`) 또는 한글(`12월 14일 (월)`, 한글은 Pretendard로 대체),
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

## 빌드

macOS 14 이상, Xcode(Swift 5.9+) 필요.

```sh
./scripts/build-app.sh          # build/Tock.app 생성 (애드혹 서명)
open build/Tock.app
open build/Tock.app --args --fullscreen   # 전체화면 시계로 바로 시작
```

개발 중에는 `swift build && .build/debug/Tock` 으로도 실행할 수 있습니다.

## 라이선스

- 아이콘: [Framework7 Icons](https://github.com/framework7io/framework7-icons) — MIT
- 서체: [Pretendard](https://github.com/orioncactus/pretendard) — SIL Open Font License 1.1

라이선스 전문은 `Resources/Licenses/`에 있습니다.
