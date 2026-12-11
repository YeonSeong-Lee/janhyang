# Rive Realm 출품 빌드 계획

2026-12-08 작성. 요건은 [rive-realm-challenge.md](rive-realm-challenge.md)를 따라요. 이 문서는 구현하는 에이전트가 읽을 지시서이기도 해서 사실은 영어 용어를 그대로 씁니다.

## 확인된 플랫폼 사실 (2026-12-08)

- CLI 1.12.0(`rive-cli-new/x/rive`)으로 지금 `.riv`를 `--publish=web`에 올렸어요(`ripplestring-probe`, https://ripplestring-probe-nhxtij.rive.to, 12/11 만료, 무료 플랜 워터마크, runtime 2.57.1).
  - 데스크톱 1280×720과 폰 390×844(dpr 3, 터치) 모두 COOP/COEP가 붙어 `crossOriginIsolated = true`였어요.
  - 줄을 긋고 튕기면 AudioContext 출력에서 소리가 났어요(peak 0.17 / 0.27).
  - GPU 수면 잉크도 그려졌어요.
  - 결론: GPU 대체 화면이나 HTML 대체 소리는 필요 없어요.
- 맨 `.riv`에는 제목도 도크도 없어요. 검은 수면과 손가락 안내만 보여요.
- `--define=NAME[=n]`과 `rive.yaml`의 `defines:`가 AnimaScript 빌드 상수가 돼요.
  - 읽을 때는 `isDefined(NAME)`으로 감싸야 해요. 감싸지 않은 이름은 컴파일 오류예요.
  - `false`는 0으로 정의돼요. 그래서 값으로 판단해야 해요.
  - 문서에는 없고 실험으로 확인했어요.
- `Context.arg()`는 rive-cli만 채워요. 게시본에서는 null로 봐요(추정).
- 스크립트는 아트보드의 모든 포인터를 받아요. `NestedArtboard`에 `isTargetOpaque`를 주면 스크립트가 진행 중인 제스처의 `pointerUp`을 잃고 `pointerExit`을 받아요. 그래서 UI는 `ScriptInputArtboard`로 받아 스크립트가 그리고 판정해요.

## 범위

캔버스 안 UI는 `STANDALONE_UI` 빌드에서만 켜요. 웹과 토스 빌드(define 없음)는 지금과 바이트 단위로 같은 동작을 유지해요.

| 항목 | Realm 빌드 동작 |
|---|---|
| 제목 | 위쪽 가운데 "Ripplestring". 처음에 서서히 나타나고, 첫 줄을 그으면 옅어져요 |
| 도크 | 아래쪽 가운데 아이콘 버튼 4개, 글자 없음 |
| ① 연주 | 데모 악구(`playPhrase`). 연주 중에는 다시 누르면 멈춰요 |
| ② 화음 줄 | 시작 화음 줄 3개를 놓아요. 다시 누르면 다음 화음(A minor → C major → F major)으로 바꿔 놓아요 |
| ③ 누르기 연주 | `tapMode` 켜기/끄기. 켜짐 상태가 보여요 |
| ④ 수면 색 | 4개 skin을 차례로 돌아요 |
| 언어 | 영어 고정(제목뿐, 나머지는 아이콘) |
| 빼는 것 | 물 위 편지, 언어 선택, 키보드 연주, 광고 |

## 구조

1. `rive/scene.rml` 안(처음엔 `ui.rml`로 나눴다가, `rive pull`이 마크업을 모두 `scene.rml`에 써서 id가 겹치므로 합쳤어요): component artboard `Title`, `DockButton`. 각 artboard에 `isComponent="true"`, 루트 `<ComponentAsset>`, 자기 view model과 default state machine을 둬요.
   - `DockButton` view model: number `icon`(0~3), boolean `hover`, `down`, `on`.
   - state machine은 이 값으로 rest/hover/press/on 상태를 바꿔요(짧은 cross-fade). 사람이 Editor에서 모양과 움직임을 다듬을 자리예요.
   - 아이콘 네 개는 같은 artboard 안 `Icon Phrase`, `Icon Seed`, `Icon Tap`, `Icon Skin` 그룹이에요. `icon` 값에 따라 하나만 보여요. 데이터 바인딩이 안 되면 icon별 artboard 4개로 나눠요.
   - `Title`: Lora(OFL)로 조판한 "Ripplestring"을 외곽선(`PointsPath`)으로 바꿔 넣어요. 폰트를 실으면 웹과 토스 `.riv`까지 약 200KB 커져서예요. 시작할 때 한 번만 약 5초 떠올랐다가 사라지는 `Intro` 애니메이션이 있고, 그 사이 줄이 놓이면(`quiet`) 바로 사라져요. 한 번 사라지면 다시 나오지 않아요. 다시 만드는 법은 `tools/title-outline/README.md`에 있어요.
   - id는 `0:500`부터 써요(한 문서 안 공유 namespace).
2. `scene.rml`의 `ScriptedLayout "Instrument"`에 `<ScriptInputArtboard name="title" …>`와 `name="dockButton"`을 추가해요.
3. 스크립트(`rive/dock.as` 새 모듈 + `main.as` 연결):
   - `@input title: Artboard?`, `@input dockButton: Artboard?`.
   - `STANDALONE_UI`가 꺼져 있으면 instance를 만들지 않아요. 그리면 지금과 완전히 같아요.
   - 켜져 있으면 버튼마다 `dockButton.instance()`(4개)와 `title.instance()`를 만들어요. `resize`에서 위치를 계산하고, `advance`에서 각 instance를 `advance`하고, `draw`에서 수면과 줄 다음에 `renderer.save/transform/draw/restore`로 그려요.
   - 위치와 판정은 host가 필요 없는 순수 함수(`DockLayout`: 화면 크기 → 버튼 사각형, 점 → 버튼 번호 또는 -1)로 만들고, `dock_test.as`로 시험해요.
   - 포인터: `pointerDown`에서 점이 버튼 안이면 그 finger id를 그 버튼의 것으로 기록하고 `event.hit()`해요. `Performance`에는 보내지 않아요. 버튼 밖이면 지금처럼 `Performance`에 줘요.
   - move/up은 press 때 기록한 주인에게만 보내요. 버튼에서 시작해 밖에서 떼면 취소돼요. 줄을 긋다가 도크 위를 지나가도 줄이 이어져요.
   - hover는 버튼이 없는 pointerMove로 `hover`를 바꿔요. 손가락에는 hover가 없어요.
   - `pointerMove`의 `type == pointerExit`도 leave로 다뤄요.
   - 동작은 버튼 위에서 뗄 때 실행해요. 연주와 화음 줄은 소리를 깨워야 해서 `wakeSound()`를 불러요. 이 동작은 누르는 그 사용자 제스처 안에서 실행되니까 브라우저 소리 제한에도 맞아요.
   - 상태(누르기 연주, 수면 색)는 view model `tapMode`, `skin`에 써요. 그래서 한 곳에만 있고, 웹 껍데기와 같은 길을 타요.
4. 화음 줄 순환: `Controls.seed`는 지금 줄이 있으면 아무것도 안 해요. 도크용으로는 "starter 줄을 지우고 다음 화음으로 다시 놓기"가 필요해요. `Performance`에 `cycleStarters()`를 추가하되, 기존 `harmonyStrings` 경로와 웹 동작은 바꾸지 않아요.
5. 레이아웃: 1280×720 같은 가로 화면에서는 도크를 아래 가운데(버튼 56pt, 간격 12)에 둬요. 폰 세로 390×844에서도 엄지가 닿는 아래쪽에 두고, safe area로 아래 24pt를 띄워요. 시작 줄이 도크와 겹치지 않게 seed 영역의 bottom을 도크 위로 제한해요(standalone 때만).

## 웹과 토스 보호

- define이 없는 빌드는 UI instance를 만들지도, 그리지도, 판정하지도 않아요.
- `scene.rml`에 새 artboard input이 생겨도 `player.ts`가 쓰는 view model 속성은 바뀌지 않아요. 새 view model 속성을 main view model에 추가하지 않아요.
- 그래도 `web/public/janhyang.riv`를 새로 서명해 복사하고 `pnpm test`(118개)를 통과시켜야 끝이에요.
- 서명 빌드는 허용량을 써요. 웹용 `--publish=local`은 마지막에 한 번만 해요.

## 허용량 규칙 (Free: 한 달 push+publish 50회)

- 반복 작업은 `--verify`, `--test`, `--screenshot`, `--commands`로만 해요. 이것들은 허용량을 쓰지 않아요.
- 게시는 관문에서만 해요.
  1. 완성 후 시험 페이지 재게시 1회(`--define=STANDALONE_UI`가 서명 빌드에 들어가는지 확인).
  2. 웹용 `--publish=local` 1회.
  3. 출품 페이지 `--publish=web` 1회.
- 2026-12-08 기준 사용량은 6회예요(시험 게시 3회, 웹용 서명 2회, 왕복 시험 push 1회).

## 완료 기준

- [x] `--verify` 0 errors, `--test` 전부 통과(새 `dock_test.as` 포함).
- [x] `--define=STANDALONE_UI`로 1280×720과 390×844 화면을 캡처했을 때 제목과 도크가 보여요. 각 버튼을 클릭하면 view model이 바뀌어요(`demoPlaying`, `stringCount`, `tapMode`, `skin`).
- [x] 줄 긋기 드래그가 도크를 가로질러도 끊기지 않고, 버튼에서 시작한 드래그는 줄을 만들지 않아요.
- [x] define 없는 빌드 캡처는 지금과 같아요(UI 없음).
- [x] 웹 `.riv` 갱신 후 `pnpm test` 통과.
- [x] 시험 페이지 재게시 후 실제 브라우저에서 도크가 동작하고 소리가 나요.

## 추가로 확인한 것 (2026-12-08)

- **Editor 왕복:** 같은 프로젝트(2057710)에 임시 파일 `ripplestring-roundtrip`(2780852)을 만들어 push한 뒤 pull했어요.
  - pull한 프로젝트도 `--verify` 0 오류, `--test` 59/59였어요.
  - define 유무 모두 화면이 push 전과 픽셀 단위로 같았어요.
  - id는 유지돼요. 다만 pull은 `scene.rml`을 통째로 다시 쓰고 주석을 지워요.
  - 첫 push는 id가 없던 객체 778개에 id를 써 넣어요. 그 변경을 커밋한 뒤 Editor 작업을 시작해요.
  - 임시 파일은 Rive 계정에 남아 있어요. 필요 없으면 Editor에서 지워요.
- **pull은 마크업을 `scene.rml` 하나에 써요.** 그래서 UI 아트보드도 `scene.rml` 안에 둬요. `ui.rml`로 나눠 두면 pull 뒤에 id가 겹쳐 빌드가 깨져요.
- **rive.to 페이지:**
  - `--drawer=hidden`으로 올리면 "Made with Rive" 툴팁이 도크 아래에 떠요.
  - 도크는 아래에서 44pt 띄웠어요.
  - 연주 버튼만 눌러도(첫 제스처) 소리가 났어요(데스크톱, 터치 모두).
- **페이지 만료:** 무료 플랜 페이지는 첫 게시 후 며칠이면 만료돼요(시험 페이지 12/11). Realm 게시물은 제출 때 파일 사본을 가져가지만, 원본 페이지가 만료된 뒤에도 게시물이 남는지는 문서에 없어요. 출품 페이지는 제출 당일 처음 게시하고, 오래 남아야 하는 링크로는 Realm 게시물 링크를 써요.
- **아직 못 한 것:** 모든 브라우저 확인은 headless Chromium이었어요. 실제 iPhone Safari와 Android Chrome에서 시험 페이지(12/11까지)를 열어 봐야 해요.

## 사람 손이 필요한 일 (Human touch 10점)

이 부분은 사용자가 Rive Editor에서 직접 해야 점수가 돼요.

1. `rive push`로 Editor에 올리기(1회 사용). 그 전에 커밋해 두면 pull 결과를 diff로 볼 수 있어요.
2. Editor에서 `DockButton`의 아이콘 모양, rest/hover/press/on 전환 곡선, `Title`의 등장 애니메이션을 직접 다듬어요.
3. `rive pull --yes` 후 `git diff`로 확인하고 커밋해요. 다시 push하기 전에는 반드시 pull해요(push가 Editor 작업을 덮어써요).
4. 출품 메모에 손으로 한 부분(아이콘 드로잉, 상태 전환 타이밍, 제목 등장)을 적어요.

## 제출 준비물

- Realm: 페이지 게시 후 Realm에서 Submit, 같은 계정으로 링크를 입력해요. 이후 재게시는 출품작을 바꾸지 않아요.
- Contra: 설명, 시연 영상, Rive 링크, 손으로 만든 부분 메모.
- 소셜 게시물(@rive_app 태그).
- 초안은 [realm-submission.md](realm-submission.md)에 둬요.
