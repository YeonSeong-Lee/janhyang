# Rive Realm Challenge 제출 초안

2026-12-16 갱신. [수상작 분석과 시연 순서](realm-craft.md)를 함께 확인하세요. 요건은 [rive-realm-challenge.md](rive-realm-challenge.md), Realm 빌드 범위는 [realm-plan.md](realm-plan.md)를 따라요.

- 제출할 글은 영어로 썼어요. Realm과 Contra가 영어 사이트라서요.
- `[직접 작성: ...]`은 작가가 직접 채울 자리예요. Editor에서 한 일은 사실대로만 적어야 해서 비워 뒀어요.
- `[링크: ...]`는 게시 뒤에 받는 URL이에요. 무료 플랜의 rive.to 페이지는 며칠 뒤 만료되니, 오래 남아야 하는 자리(Contra, 소셜)에는 Realm 게시물 링크를 넣어요([realm-plan.md](realm-plan.md#추가로-확인한-것-2026-12-08)).
- 이 초안은 다섯 버튼이 있는 Realm 단독판 기준이에요. 웹에서도 두 잉어와 달빛이 보여요. 방금 연주한 리듬을 다른 화음으로 다시 듣는 기능은 Realm 단독판에서만 쓸 수 있어요.

## 1. 제목과 한 줄 소개

**Ripplestring (물결현)**

> Draw the strings. Play with the koi. When you stop playing, the pond keeps composing.

## 2. Contra 설명

> Draw a string across the pond. Pull it sideways and let go. The vermilion koi turns toward your note. Draw a second string close by and watch the blue koi turn when that string answers.
>
> Now lift your hand. The vermilion koi brushes a string with its body. The blue koi catches one with its tail, leaving a softer, longer note. Draw another string across their path and listen to what changes. Start playing again and the koi give you the lead.
>
> **Try changing chords halfway through a phrase.** Tap the three lines beside Play to set down three strings. Tap out a rhythm on them. After two notes, a gold ripple around Play tells you the pond remembers. Press Play, then tap the three lines again while you listen. The next notes shift from A minor to C major to F major, one tap at a time. Your rhythm stays intact. Strings you draw by hand keep their pitch.
>
> Pull farther for a stronger note, or turn on the middle button to play with several fingers at once. The pond keeps your last twelve notes. The koi leave your recording untouched. After playback, your next note starts a new take.
>
> On an empty pond, try the rain button on the right. Draw a string under a falling drop to catch it and change the tune.
>
> The entire instrument runs in one Rive file. AnimaScript drives the koi and synthesizes each note as you play. A WGSL wave simulation bends the moonlight at the point of contact.
>
> **Credits** [직접 작성: 이름과 실제 역할]. Title lettering based on Lora (SIL OFL 1.1).

## 3. "Made by hand" 메모 틀

[Rive Editor 작업 가이드](realm-editor.md)에서 현재 버튼과 제목을 확인하고, 직접 편집한 항목의 전후 화면과 이유를 기록해 두세요.

Human touch(10점) 심사에 쓰이는 메모예요. 실제로 한 일만 남기고 나머지 줄은 지워요. 스크립트와 AI 도움을 받은 부분은 숨기지 않고 따로 적어요. 심사 기준 문구("If you use agents or the Rive CLI, don't stop there")에 맞추려면, 무엇을 넘겨받아 Editor에서 어디까지 손댔는지 보여주는 게 좋아요.

> **Made by hand in the Rive Editor**
>
> - **Dock icons:** [직접 작성: 다섯 아이콘(Phrase, Seed, Tap, Skin, Rain) 중 실제 편집한 것을 어떻게 그렸는지. 펜 도구, 선 굵기, 참고한 모양]
> - **Button states:** [직접 작성: rest/hover/press/on 전환 곡선과 타이밍을 어떻게 정했는지]
> - **Title entrance:** [직접 작성: "Ripplestring" 제목이 나타나고 옅어지는 움직임]
> - **Water palettes:** [직접 작성: 네 수면 색을 직접 골랐다면 그 과정. 아니면 이 줄은 지워요]
> - **Other:** [직접 작성: Editor에서 직접 한 다른 작업. 없으면 지워요]
>
> **Scripted or AI-assisted**
>
> I used Codex and the Rive CLI to implement and test the moon reflection, procedural koi, their contact with vibrating strings, rain icon, button states, quick plucks, note markers and live chord changes. The demo was rendered from scripted gestures using the instrument’s own audio.
>
> [직접 작성: 기존 현 물리·소리·입력과 다른 도구의 지원 범위를 확인해 추가]
>
> **Process:** [직접 작성: 예를 들어 CLI로 구조를 만들고, `rive push` 뒤 Editor에서 다듬고, `rive pull`로 가져온 흐름. 실제로 한 순서대로만 적어요]

Editor 작업 전후 화면이나 `git diff`가 있으면 Contra 글에 이미지로 붙일 수 있어요.

## 4. 시연 영상

### 현재 시연본

[렌더 스크립트](../tools/demo-video/realm.py)로 만든 1280×720, 60fps 영상이에요. 각 장면은 새 수면에서 시작해요. 실제 연주 엔진의 합성음을 사용했고 포인터 입력도 스크립트로 재현했어요. 게시 페이지를 직접 녹화한 영상과 구분하세요.

| 구간 | 화면 | 들어볼 것 |
| --- | --- | --- |
| 0–7.6초 | 길이가 다른 두 현을 긋고 당겨요. | 음높이 차이와 늦게 따라오는 메아리 |
| 7.6–14.6초 | 손을 떼고 잉어에게 연주를 맡겨요. | 주홍빛 몸통과 푸른 꼬리가 현을 스칠 때 울리는 네 음 |
| 14.6–27.7초 | 여섯 음을 두드리고 ▶로 재생해요. 노을로 바꾸고 C장조로 다시 재생하다가 중간에 ②를 눌러요. | A단조로 들었던 리듬이 두 번째 재생에서는 C장조에서 F장조로 이어져요. |
| 27.7–39초 | 빗방울이 경사진 현을 타고 내려와 새로 그린 현에 닿아요. | 튀는 높이가 줄어들면서 소리도 작아져요. |

정사각형 보조 영상 `rive/build/Koi-rhythm.mp4`는 기본 모드에서 여섯 음을 치고 재생 도중 화음을 바꾼 뒤 잉어가 이어받는 15초짜리 장면이에요. 긴 영상과 함께 `rive/build/Ripplestring-Realm.zip`에 들어 있어요. ZIP에는 Editor 사본도 있으니 공개 게시물에는 영상과 표지만 골라 올리세요.

### 녹화 팁

- **소리:** 시스템 오디오를 직접 녹음해요. 녹화 도구가 시스템 오디오를 담는지 짧게 시험 녹화해서 먼저 확인해요. 마이크 소리는 끄고, 녹화 전에 알림도 꺼요.
- **화질:** 60fps로 녹화해요. 물결이 부드럽게 보여야 하고, 30fps에서는 파문이 끊겨 보여요. 데스크톱은 1280×720 이상이에요.
- **휴대폰:** 화면 녹화로 찍으면 손가락이 안 보여요. 터치 표시를 켜거나, 손이 보이게 다른 기기로 찍어요. 이때도 소리는 기기 내부 녹음으로 받아요.
- **게시본:** 영상은 최종 게시 페이지에서 녹화해요. 무료 플랜 시험 페이지에는 워터마크가 붙어요.
- **길이:** 소셜 권장이 30초 이상이라 45–60초면 두 곳에 같은 영상을 쓸 수 있어요. X용으로는 첫 장면부터 소리가 나도록 2번 장면부터 시작하는 짧은 편집본도 고려해요.

## 5. 소셜 게시물

채널은 X로 정했어요(2026-12-08). 아래 글은 X와 Threads 기준 280자 이하예요. 영상을 첨부해요.

**영어**

> Draw strings on a moonlit pond. Pluck them, then lift your hand and let the koi play. I built Ripplestring (물결현) in Rive with real-time sound and GPU water. #RiveRealmChallenge @rive_app
>
> [링크: Realm 페이지]

**한국어**

> 달이 비친 연못에 현을 그어 보세요. 직접 튕기다가 손을 떼면 주홍빛 잉어의 몸통과 푸른 잉어의 꼬리가 현을 스치며 연주를 이어가요. 물결현을 Rive로 만들었어요. #RiveRealmChallenge @rive_app
>
> [링크: Realm 페이지]

해시태그 `#RiveRealmChallenge`는 공식 태그인지 확인하지 않았어요. 필수는 @rive_app 태그뿐이에요.

## 6. 제출 전 점검

### 필수 요건

- [ ] Realm 페이지 게시: [링크: rive.to 페이지]
- [ ] Realm에서 Submit, 스태프 검토 요청
- [ ] Contra 글: 2절 설명 + 영상 + Rive 링크 + 3절 메모
- [ ] Rive 링크(invite 또는 embed URL): [링크: Rive 파일]
- [ ] 시연 영상: [링크: 영상]. 로컬 초안은 `rive/build/Ripplestring.mp4`예요. 최종본은 Editor 작업 뒤 실제 화면에서 녹화해요
- [ ] @rive_app 태그 소셜 게시: [링크: 게시물]
- [ ] Realm 컨트롤 표시: 터치(선택지는 터치, 키보드, 게임패드). 키보드 연주는 Realm 빌드에서 빠졌어요
- [ ] 마감: 2026-12-15 11:59pm PST(한국 시간 12-16 16:59)

### 심사 기준별 점검

| 기준 | 점수 | 확인할 것 |
| --- | --- | --- |
| 창의적 콘셉트 | 10 | 한 줄 소개만 읽어도 "선 → 현 → 물결" 흐름이 보이는지 |
| 경험의 깊이 | 10 | 첫 화면에서 할 일이 보이는지(제목, 안내, 도크). 화음 줄과 데모 연주가 Realm 빌드에서 동작하는지 |
| Human touch | 10 | 3절 메모의 `[직접 작성]`을 모두 채웠는지. Editor에서 편집한 사본의 변경이 최종 게시본에도 들어갔는지 |
| 인터랙티브 모션 디자인 | 5 | 버튼 상태 전환과 제목 등장이 영상에 잡혔는지. 파문이 손을 뗀 자리에서 시작하는지 |
| 완성도 | 5 | 1280×720, 390×844, 844×390에서 도크가 겹치지 않는지. 실제 브라우저에서 소리가 나는지. 워터마크가 없는지 |

### 마지막 확인

- [ ] 이 문서의 `[직접 작성: ...]`과 `[링크: ...]`가 하나도 남지 않았어요
- [ ] 설명에 적은 기능(5개 버튼, 4개 수면 색, 3개 화음)이 게시본과 같아요
- [ ] Credits에 폰트 라이선스(OFL)를 적었어요
