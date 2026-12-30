# Daylight Compare (Avalonia)

릴리스·버전·패키징·정보 창·아이콘·라이선스·UI/UX·글꼴·언어·테마는
https://github.com/jejezz/application-release-templates/tree/main/conventions
규약을 따른다. 이 앱에 적용된 규약 버전: conventions-v1

Beyond Compare와 같은 역할(폴더·텍스트·바이너리·이미지 비교, 병합, 동기화)을 하는 C#/Avalonia(.NET 10) 데스크톱 앱. Daylight 패밀리.
계획·결정·위험은 [ROADMAP.md](ROADMAP.md). **지금 위치: `v0.1.0` 릴리스(2026-11-14). 3단계(텍스트 비교) 구현 완료 — 3a 엔진·비교 창·편집·저장·편의(차이만 보기·찾기·클립보드 비교), 3b CLI·단일 실행·`--wait`·종료 코드. 4단계(폴더 비교) 진행 중 — 4a 엔진·BC 필터 문법, 4b 폴더 비교 창(BC 색·보기 필터·복사·삭제)과 홈 창 개편(Daylight PDF 구성, 놓으면 맞는 창) 완료, 4c(원격 해시 → 원격 연결 화면 → 세션 → 명령줄 → Commander 연동) 진행 중 — 4c-1 원격 해시 완료, 다음은 4c-2 원격 연결 화면.**

- **Beyond Compare에 익숙한 사용자가 쓴다 (가장 먼저 지키는 규칙).** 화면 모습은 달라도 되지만 단축키·명령 이름과 범위·필터 문법·병합 과정·명령줄은
  BC와 같거나 가깝게, 아이콘이 달라도 BC에 있는 기능은 제공한다. 새 기능·키를 정하기 전에 [BC_COMPAT.md](BC_COMPAT.md)에서 BC의 이름·키·흐름을 찾고,
  만든 뒤 그 표의 상태를 고친다. 자체 키를 새로 만들지 않는다(BC에 없는 기능만 예외, 그때도 BC 키와 겹치지 않게).
- **파일 비교에서 파일 전체를 복사하는 일은 절대 없다 (사용자 결정).** 파일의 내용이 전부 달라도 합치는 것은 **사용자가 골라 틀로 감싼 줄뿐**이고,
  무엇을 합칠지·되돌릴지·버릴지는 모두 사용자의 몫이다. 구간(차이 블록) 통째 복사나 "양쪽을 같게" 같은 단추·단축키를 만들지 않는다
  (`DiffEdits.CopyRows` + `CoversWholeSource`가 막는다). 파일 전체를 옮기는 일은 **폴더 비교의 Copy to Right/Left**가 맡는다.
- **UI 스레드에서 디스크·네트워크를 만지지 않는다.** 존재 확인(`Directory.Exists`·`File.Exists`)·목록·읽기는 모두 `Task.Run`(또는 엔진 안의 백그라운드)에서 한다 —
  네트워크 드라이브에서는 호출 하나가 수십 초 걸리고, UI 스레드에서 이어지는 `await`가 쌓이면 입력·그리기보다 먼저 처리되어 앱이 통째로 멈춘다
  (폴더 비교 엔진 `FolderComparer.RunAsync`와 `CompareSources.LoadAsync`는 스스로 백그라운드로 보낸다). 새 코드는 시험 `FolderCompareResponsivenessTests`처럼 UI 응답을 재 본다.
- **형제 `../daylight-commander-avalonia`가 기준이다.** 원격(SFTP·FTP·WebDAV)·작업 큐·에디터·압축·테마·설정·정보 창·업데이트는
  새로 만들지 않고 거기서 **복사**해 온다(ROADMAP §2-3, 복사로 시작 확정). 복사한 파일은 첫 줄 근처에 출처를 남기고
  (`// From daylight-commander-avalonia @ <커밋>`), 고친 곳이 Commander에도 필요하면 적어 둔다. 0단계의 기준 커밋은 `.copied-from`(`0f38100`), 1단계는 `4686eb7`.
  공유 라이브러리로 뽑는 것은 4단계 끝에 다시 판단한다(2단계에서 보류). 정책 파일 패턴은 `../jacksbean-avalonia`의 `PolicyStore`를 따른다.
- **Look and feel**은 규약 `conventions/ui-ux.md`, `theming.md`와 Daylight Commander의 모습을 따른다. 다른 점만 [UI_UX.md](UI_UX.md)에 적는다.
  색은 `{DynamicResource App...}`로만 읽는다.
- **창 정책**: 비교·병합·정책 편집·설정은 독립 `Window`, 짧은 질문은 대화상자.
- **제목 표시줄과 앱 바**: 규약 `title-bar.md`를 적용했다(2026-12-30). OS가 그리는 제목 표시줄을 `Platform/TitleBarStyle`(규약 템플릿 사본)이 바로 아래 면과 같은 색으로 칠하고, 창 테두리는 구분선 색을 섞은 색이다. 홈 창만 제목을 숨긴다. 비교 창은 탭이 하나면 앱 바, 둘 이상이면 탭 줄의 색이다(`CompareTopSurface`). 새 OS 창을 만들면 생성자에서 `TitleBarStyle.Attach`를 부른다. macOS는 **미확인**, Linux는 그대로다.
- **새 창·대화상자·단추는 [UI_UX.md "창 크롬과 대화상자 단추"](UI_UX.md#창-크롬과-대화상자-단추)를 따른다** (공통 정책 원문: `snapdock-flutter/docs/WINDOW_CHROME.md`, 어긋나면 원문 우선).
  먼저 A/B/C/D/E 분류를 정한다 — 인-윈도 모달(A)은 별도 `Window`·타이틀바 없이 오버레이로, 단추는 주 동작 하나만 채운 알약(`accent`)·보조는 글자 단추(`text`), 회색 칩 금지.
  현재 코드 중 어긋난 곳은 같은 절 §7 목록(정책 적용 예정)에 있고 따로 옮긴다 — 새 코드가 그 패턴을 베끼지 않는다.
- 구조: `Presentation(App) → Services → Domain ← Data`. 프로젝트로 나눠 의존 방향을 컴파일러가 지킨다. 비교 엔진(diff·판정·정책 해석)은
  UI·IO 없는 Domain에 두고 골든 파일로 시험한다.
- **NativeAOT가 기본 배포 형태.** 의존성을 추가할 때마다 `scripts\publish-aot.ps1`로 AOT 게시가 되는지 확인한다.
  JSON은 `System.Text.Json` 소스 생성기, P/Invoke는 `LibraryImport`.
- 정책 파일은 사용자 데이터 폴더의 `policy.json`(schema 1). 겹치기는 JSON에서(`PolicyJson.Merge`) 한 뒤 타입으로 읽는다 — 새 규칙 키는 `PolicyRules`의 `Parse`와 `BuiltinPolicy`에 함께 더한다.
- 정체성·버전은 `Directory.Build.props` 하나 (`AppIdentity`/`AppVersion`이 어셈블리 메타데이터로 읽음).
  표시 이름 `Daylight Compare`, 식별자 `art.zoomon.daylightcompare`(릴리스 후 변경 금지), 파일·설정 폴더 이름 `DaylightCompare`,
  Inno Setup `AppId` GUID는 `installer/windows/app.iss` (변경 금지). 첫 정식 릴리스 전 버전은 `0.1.0-rc.N`.
- 화면 문구는 `IAppStrings`(ko/en, `Localization/`), XAML은 `{DynamicResource Str.*}`, 코드는 `Strings.Current`로 읽는다
  (새 문구는 인터페이스 → 한국어 → 영어 순, XAML에서 쓰면 `Strings.PublishResources`에도 더한다).
- 앱 아이콘은 겹친 파랑 문서 두 장 + 양방향 화살표 + 오른쪽 아래 고양이 발자국 도장이다(2026-12-18, 규약 icons.md의 "도장 방식"). `python3 tool/icon/make_compare_icon.py`가 직접 그려
  `assets/icon/`, `src/DaylightCompare.App/Assets/app_icon.ico·png`, `installer/macos/app_icon_1024.png`·`AppIcon.icns`, `installer/linux/app_icon.png`을 만든다.
  판은 크림색 단색, Windows·Linux는 판 없이 문서만. 도장은 모든 앱이 같은 크기(마스터 1024px에서 388px)이고 높이는 터미널·커맨더와 같은 약 91%다. 손으로 고치지 않는다.
  `.icns`는 `scripts/package-macos.sh`가 앱 번들 `Contents/Resources`에 복사한다(`Info.plist`의 `CFBundleIconFile`=`AppIcon`). `generate_icons.py`는 공통 파일 사본이라 건드리지 않는다. 고양이 원본·`cat.json`은 쓰지 않는다.
- 화면은 `tests/DaylightCompare.App.Tests`(Avalonia Headless + Skia)로 창을 띄우지 않고 그려 본다. `DCMP_SHOTS=<폴더>`를 주면 PNG를 남긴다 — 화면을 바꾸면 그림으로 확인한다.
- 테스트: `dotnet test DaylightCompare.slnx`. 원격 통합 테스트는 asyncssh·pyftpdlib·wsgidav·cheroot가 있는 파이썬이 있어야 돌고(없으면 건너뜀), 다른 파이썬은 `DC_TEST_PYTHON`으로 준다. 실행: `dotnet run -c Release --project src\DaylightCompare.App`.
- **브랜치 운영 — `staging` (사용자 결정, 2026-11-13. push는 2026-12-30에 바꿈).**
  0. **`staging`이 있으면 `staging`이 최신이다 — `origin/main`이 아니다.** 새 기능·수정 브랜치는 **항상 `staging`에서 딴다**(`git checkout -b <브랜치> staging`). `origin/main`에서 따면 `staging`에만 있는 고침이 빠진다.
  1. 작업은 기능·수정 브랜치(worktree)마다 하고, **커밋한 뒤 `staging`으로 머지**한다(`git checkout staging && git merge --no-ff <브랜치>`). `staging`은 `origin/main`에서 만들고, 확인(빌드·관련 시험)이 통과해 머지했으면 **묻지 말고 `origin/staging`에 push한다**. 확인이 실패하면 머지하지 말고 알린다.
  2. **사용자의 빌드·실행 시험은 `staging`에서 한다.** 써 보게 할 것은 반드시 `staging`에 합쳐 두고, 체크아웃도 `staging`으로 둔다 — 고침이 다른 브랜치에만 있어 "고쳤는데 또 그렇다"가 되지 않게.
  3. **`staging`에서 사용자의 검증이 끝나면** 그때 PR을 만들어 올리고 `main`으로 병합한다. 검증 전에 브랜치마다 PR을 먼저 올리지 않는다.
  4. PR이 병합되면 `staging`을 `origin/main`에 맞춘다(병합·정리). 병합 끝난 기능 브랜치는 사용자에게 물어 지운다.
- `staging`까지의 커밋·머지·push는 묻지 않고 한다(위 1). 앱 창은 요청받을 때만 띄운다. 한 번에 한 단계.
- **시험은 바꾼 부분과 관련된 것만 돌린다.** 전체 시험(`dotnet test DaylightCompare.slnx`, 2분 이상)은 사용자가 요청하거나 먼저 물어보고 허락받았을 때만.
