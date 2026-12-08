# Rive Realm Challenge 제출 초안

2026-12-08 작성. 요건은 [rive-realm-challenge.md](rive-realm-challenge.md), Realm 빌드 범위는 [realm-plan.md](realm-plan.md)를 따라요.

- 제출할 글은 영어로 썼어요. Realm과 Contra가 영어 사이트라서요.
- `[직접 작성: ...]`은 작가가 직접 채울 자리예요. Editor에서 한 일은 사실대로만 적어야 해서 비워 뒀어요.
- `[링크: ...]`는 게시 뒤에 받는 URL이에요. 무료 플랜의 rive.to 페이지는 며칠 뒤 만료되니, 오래 남아야 하는 자리(Contra, 소셜)에는 Realm 게시물 링크를 넣어요([realm-plan.md](realm-plan.md#추가로-확인한-것-2026-12-08)).
- 이 초안은 [realm-plan.md](realm-plan.md)의 캔버스 안 제목과 도크(데모 연주, 화음 줄, 누르기 연주, 수면 색)가 완성된 빌드를 기준으로 해요. 빠지는 기능이 생기면 2·4·5절에서 그 기능을 지워요.

## 1. 제목과 한 줄 소개

**Title:** Ripplestring

Contra 글 제목에 한국어 이름을 함께 쓸 경우: `Ripplestring (물결현)`

**One-line pitch** (120자 이하예요)

> Draw a line on dark water and it becomes a string. Pull, let go, and listen to it ripple.

예비 문구예요.

> A wordless string instrument on dark water: draw strings, pluck them, watch the sound spread.

## 2. Contra 설명 (약 210단어)

> **Ripplestring** is a small instrument made of water. Every line you draw on the dark surface becomes a string. Long strings sing low and short strings sing high: pitch comes straight from the length you draw, with no snapping to a scale. When you pull a string and let go, a ripple spreads from the spot you released it, and ink drifts across the water.
>
> **How to play**
> 1. Draw a line across the water.
> 2. Grab the middle of that string, pull it sideways, and let go.
> 3. Draw a second string of a different length and pluck the two in turn.
>
> The dock at the bottom has four wordless buttons: play a short demo phrase, lay down starter strings (A minor, C major, F major), switch on tap mode to sound strings with a touch, and cycle through four water colours (Night, Dusk, Forest, Moonlight). A wordless guide in the canvas shows the first gesture.
>
> **Under the surface**
> Everything runs inside a single .riv file. The sound is synthesized in real time by an AnimaScript audio processor: each note is a plucked-string model, a delay line fed back through a gentle low-pass, so any pitch can sound without a recorded sample. The water is a GPU simulation written in WGSL and drawn on a GPU Canvas.
>
> **Credits**
> [직접 작성: 이름, 역할(design·code·sound·motion), 제목 글꼴(Lora, SIL OFL 1.1, 외곽선으로 변환), AI 도구 사용 고지]

## 3. "Made by hand" 메모 틀

Human touch(10점) 심사에 쓰이는 메모예요. 실제로 한 일만 남기고 나머지 줄은 지워요. 스크립트와 AI 도움을 받은 부분은 숨기지 않고 따로 적어요. 심사 기준 문구("If you use agents or the Rive CLI, don't stop there")에 맞추려면, 무엇을 넘겨받아 Editor에서 어디까지 손댔는지 보여주는 게 좋아요.

> **Made by hand in the Rive Editor**
>
> - **Dock icons:** [직접 작성: 네 아이콘(Phrase, Seed, Tap, Skin)을 어떻게 그렸는지. 펜 도구, 선 굵기, 참고한 모양]
> - **Button states:** [직접 작성: rest/hover/press/on 전환 곡선과 타이밍을 어떻게 정했는지]
> - **Title entrance:** [직접 작성: "Ripplestring" 제목이 나타나고 옅어지는 움직임]
> - **Water palettes:** [직접 작성: 네 수면 색을 직접 골랐다면 그 과정. 아니면 이 줄은 지워요]
> - **Other:** [직접 작성: Editor에서 직접 한 다른 작업. 없으면 지워요]
>
> **Scripted or AI-assisted**
>
> [직접 작성: 어떤 부분을 AnimaScript와 Rive CLI로 만들었는지(현 물리, 소리 합성, WGSL 수면 시뮬레이션, 입력 처리), 그리고 AI 코딩 도구를 어디까지 썼는지를 작가의 말로 적어요]
>
> **Process:** [직접 작성: 예를 들어 CLI로 구조를 만들고, `rive push` 뒤 Editor에서 다듬고, `rive pull`로 가져온 흐름. 실제로 한 순서대로만 적어요]

Editor 작업 전후 화면이나 `git diff`가 있으면 Contra 글에 이미지로 붙일 수 있어요.

## 4. 시연 영상

### 장면 목록 (약 55초)

소리가 핵심이라 영상 전체에 악기 소리를 그대로 담아요. 배경 음악과 자막 음성은 넣지 않아요.

| # | 시간 | 화면 | 보여줄 것 |
| --- | --- | --- | --- |
| 1 | 0:00–0:05 | 데스크톱 | 빈 검은 수면, 제목이 나타남, 손가락 안내 |
| 2 | 0:05–0:13 | 데스크톱 | 긴 현 하나를 긋고 당겼다 놓기. 파문과 잉크가 번지고 낮은 음 |
| 3 | 0:13–0:21 | 데스크톱 | 짧은 현을 하나 더 긋고 두 현을 번갈아 튕기기. 높낮이 차이가 들리게 |
| 4 | 0:21–0:30 | 데스크톱 | 도크의 화음 줄 버튼으로 시작 줄을 놓고, 데모 연주 버튼으로 악구 듣기 |
| 5 | 0:30–0:37 | 데스크톱 | 수면 색 버튼을 눌러 네 색을 차례로 보여주기(연주는 계속) |
| 6 | 0:37–0:47 | 휴대폰(세로) | 누르기 연주를 켜고 여러 현을 손가락으로 두드리기 |
| 7 | 0:47–0:55 | 휴대폰 또는 데스크톱 | 잔잔해지는 수면, 마지막 한 음. 끝에 "Ripplestring"과 [링크: Realm 페이지] |

### 녹화 팁

- **소리:** 시스템 오디오를 직접 녹음해요. 녹화 도구가 시스템 오디오를 담는지 짧게 시험 녹화해서 먼저 확인해요. 마이크 소리는 끄고, 녹화 전에 알림도 꺼요.
- **화질:** 60fps로 녹화해요. 물결이 부드럽게 보여야 하고, 30fps에서는 파문이 끊겨 보여요. 데스크톱은 1280×720 이상이에요.
- **휴대폰:** 화면 녹화로 찍으면 손가락이 안 보여요. 터치 표시를 켜거나, 손이 보이게 다른 기기로 찍어요. 이때도 소리는 기기 내부 녹음으로 받아요.
- **게시본:** 영상은 최종 게시 페이지에서 녹화해요. 무료 플랜 시험 페이지에는 워터마크가 붙어요.
- **길이:** 소셜 권장이 30초 이상이라 45–60초면 두 곳에 같은 영상을 쓸 수 있어요. X용으로는 첫 장면부터 소리가 나도록 2번 장면부터 시작하는 짧은 편집본도 고려해요.

## 5. 소셜 게시물

채널은 X로 정했어요(2026-12-08). 아래 글은 X와 Threads 기준 280자 이하예요. 영상을 첨부해요.

**영어**

> Ripplestring: draw a line on dark water and it becomes a string. Pull it, let go, and the sound ripples out.
>
> Real-time plucked-string synthesis and a GPU water sim, all in one .riv. Made for the #RiveRealmChallenge @rive_app
>
> [링크: Realm 페이지]

**한국어**

> 물결현: 검은 수면에 선을 그으면 현이 돼요. 당겼다 놓으면 소리가 물결로 번져요.
>
> 실시간 현 소리 합성과 GPU 수면 시뮬레이션을 .riv 파일 하나에 담았어요. #RiveRealmChallenge @rive_app
>
> [링크: Realm 페이지]

해시태그 `#RiveRealmChallenge`는 공식 태그인지 확인하지 않았어요. 필수는 @rive_app 태그뿐이에요.

## 6. 제출 전 점검

### 필수 요건

- [ ] Realm 페이지 게시: [링크: rive.to 페이지]
- [ ] Realm에서 Submit, 스태프 검토 요청(늦어도 12/14)
- [ ] Contra 글: 2절 설명 + 영상 + Rive 링크 + 3절 메모
- [ ] Rive 링크(invite 또는 embed URL): [링크: Rive 파일]
- [ ] 시연 영상: [링크: 영상]. 소리가 담긴 32초 초안이 `~/Downloads/janhyang-realm/ripplestring-demo-draft.mp4`에 있어요(헤드리스 렌더, `tools/demo-video/`). 최종본은 Editor 작업 뒤 실제 화면에서 녹화해요
- [ ] @rive_app 태그 소셜 게시: [링크: 게시물]
- [ ] Realm 컨트롤 표시: 터치(선택지는 터치, 키보드, 게임패드). 키보드 연주는 Realm 빌드에서 빠졌어요
- [ ] 마감: 2026-12-15 11:59pm PST(한국 시간 12-16 16:59)

### 심사 기준별 점검

| 기준 | 점수 | 확인할 것 |
| --- | --- | --- |
| 창의적 콘셉트 | 10 | 한 줄 소개만 읽어도 "선 → 현 → 물결" 흐름이 보이는지 |
| 경험의 깊이 | 10 | 첫 화면에서 할 일이 보이는지(제목, 안내, 도크). 화음 줄과 데모 연주가 Realm 빌드에서 동작하는지 |
| Human touch | 10 | 3절 메모의 `[직접 작성]`을 모두 채웠는지. Editor 작업이 `rive pull` 뒤 커밋되어 게시본에 들어갔는지 |
| 인터랙티브 모션 디자인 | 5 | 버튼 상태 전환과 제목 등장이 영상에 잡혔는지. 파문이 손을 뗀 자리에서 시작하는지 |
| 완성도 | 5 | 1280×720과 390×844에서 도크가 겹치지 않는지. 실제 브라우저에서 소리가 나는지. 워터마크가 없는지 |

### 마지막 확인

- [ ] 이 문서의 `[직접 작성: ...]`과 `[링크: ...]`가 하나도 남지 않았어요
- [ ] 설명에 적은 기능(4개 버튼, 4개 수면 색, 3개 화음)이 게시본과 같아요
- [ ] Credits에 폰트 라이선스(OFL)를 적었어요
