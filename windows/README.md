# Tock for Windows

맥 버전과 같은 디자인·기능의 윈도우 시계입니다. C# · WPF(.NET Framework 4.8)로 만들어 런타임 설치 없이 `Tock.exe` 하나로 실행됩니다.

- **지원**: Windows 10 · 11 (화면 공유·녹화에서 숨기기는 Windows 10 2004 이상)
- **설정 저장**: `%APPDATA%\Tock\settings.ini`
- **단축키**: `Ctrl+Alt+T` 시계 · `S` 초 · `L` 위치 고정 · `P` 진행률 · `F` 전체화면 · `M` 모드 · `G` 시작/일시정지 · `E` LAP/초기화/알림 끄기
  - `Ctrl+Alt`(AltGr)로 글자를 입력하는 자판에서는 그 키만 `Ctrl+Alt+Shift`로 바뀝니다.

## 설치

zip을 풀고 `Tock.exe`를 원하는 폴더에 둔 뒤 실행하세요. 코드 서명이 없어 SmartScreen 경고가 나오면 **추가 정보 › 실행**을 누르면 됩니다.

## 빌드

.NET SDK만 있으면 윈도우와 맥 어디서든 빌드됩니다.

```sh
dotnet build windows/Tock.csproj -c Release
swift scripts/windows-data.swift      # 맥에서 번역·국가·아이콘이 바뀌었을 때 데이터 다시 추출
```

`Tock.exe --selftest 폴더`는 13개 언어의 시계와 설정 화면을 그려 배치를 검사합니다. 저장소 폴더에서 실행하면 일정 문장을 맥 버전과 똑같이 읽는지도 `windows/tests/agenda.tsv`로 확인합니다.
GitHub Actions가 이 검사와 실제 클릭·드래그·단축키 조작(`smoke.ps1`)을 윈도우에서 실행합니다.

## 맥 버전과 다른 점

- 일정은 직접 적은 것만 다룹니다. Apple 캘린더나 Google 캘린더 가져오기는 맥 버전에만 있습니다. 적은 일정은 `settings.ini`에만 저장됩니다.
- 잠근 시계에는 입력란이 없어, "일정 적기…"는 설정의 일정 탭을 엽니다.
- 메뉴 막대 대신 트레이 아이콘을 씁니다. 최소화하면 아이콘에 시각이 나옵니다.
- "모든 데스크탑에 표시"는 없습니다. 윈도우가 일반 앱에 이 기능을 공개하지 않습니다.
- 타이머 알림에는 버튼이 없습니다. "1분 더"는 우클릭 메뉴에 있습니다.
- 남은 시간은 트레이 아이콘에 두 단위(분:초, 시:분)로 나옵니다.
