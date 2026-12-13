# Rive Realm Challenge 출품 요건과 일정

2026-12-07 작성. 원본: [Claude Docs 문서](https://claude.ai/artifact/3YD4k284M26prypYpnJcQW)

## 요약

마감은 **2026-12-15 오후 11:59 PST**, 한국 시간으로 **2026-12-16(수) 오후 4:59**예요. 12월 7일 기준으로 약 8일 남았어요.

- 출품하려면 Rive Realm에 게시해야 해요. Realm은 rive.to 플레이어로 `.riv`만 실행하므로, 웹 셸에만 있는 도크 기능은 보이지 않아요.
- 40점 중 10점이 Human touch예요. Rive Editor에서 직접 다듬은 부분을 만들고, 그 내용을 제출 글에 적어야 해요.
- Contra 제출과 별도로 @rive\_app을 태그한 소셜 게시물도 필수예요.

## 출품 요건

작품을 **Rive Realm에 게시**하고, Contra에 설명·영상·링크를 올리고, 소셜에 @rive\_app 태그 글을 올려야 해요. 아래는 [Contra 가이드라인](https://contra.com/community/topic/riverealmchallenge/guidelines)과 [Realm 제출 페이지](https://rive.app/realm?view=make)의 내용이에요.

| 항목 | 내용 |
| --- | --- |
| 마감 | Dec 15, 11:59pm PST (한국 시간 12-16 16:59) |
| 과제 | Realm에 올릴 작품(게임, 스토리, 오디오 경험 등)을 만드는 것. 승인된 작품은 게시되고, 플레이 시간에 따라 로열티를 받아요 |
| Realm 게시 | Rive CLI로 publish해 rive.to 링크를 받은 뒤 Realm에 제출하고, Rive 스태프의 검토를 받아요. Rive 계정으로 로그인해야 해요 |
| Contra 제출물 | 짧은 설명, 작동 영상, Rive invite 링크나 embed URL, Rive Editor에서 직접 만들거나 다듬은 부분에 대한 메모 |
| 소셜 공유(필수) | X, LinkedIn, Instagram 중 한 곳에 @rive\_app을 태그해 게시. 30초 이상 영상, Realm 링크, 1\~2문장 설명을 권장 |
| 복수 출품·기존 작업 | 별도 글로 여러 개 출품 가능. 직접 만든 작업이면 기존 프로젝트도 허용 |
| 심사(40점) | 창의적 콘셉트 10, 경험의 깊이 10, Human touch 10, 인터랙티브 모션 디자인 5, 완성도 5 |
| 상금 | 1등 $5,000, 2등 $3,000, 3등 $2,000 (총 $10k) |

Human touch 항목에는 이런 설명이 붙어 있어요. "If you use agents or the Rive CLI, don't stop there. Take your project further in the Rive Editor and bring your own art, style, and motion sensibility." 작품 컨트롤에는 터치, 키보드, 게임패드 중 무엇을 지원하는지 표시해요. 이용약관(terms & conditions) 본문은 페이지에 따로 열리지 않았어요.

## 12월 13일 변경 사항

Realm 단독판에는 제목, 다섯 버튼, 물고기 두 마리, 빗방울, 내 연주 재생과 화음 전환이 들어갔어요. 최신 검증 기록은 [수상작 분석](realm-craft.md), 영상과 제출 문구는 [출품 초안](realm-submission.md)을 확인하세요.

## 12월 7일 당시 상태와 격차

`.riv` 단독 실행은 12월 7일에 headless `rive` 도구(`--screenshot`, `--data-dump`, `--render-audio`)로 확인했어요. 핵심 연주는 캔버스 안에서 모두 동작하지만, 도크 기능은 웹 셸(`web/src`)의 HTML에만 있어요.

| 기능 | `.riv` 단독 | 출품 전 결정 |
| --- | --- | --- |
| 선 긋기, 튕기기, 소리 | 동작 | 없음 |
| 캔버스 안 사용 안내, 휴대폰 터치 | 동작 | 없음 |
| 수면 색(skin), 누르기 연주(tapMode) 로직 | 동작, 전환 UI는 없음 | 캔버스 안 토글을 만들지 |
| 시작용 현, 예시 연주 | HTML에만 있음 | 캔버스로 옮길지 |
| 수면 편지(공유·답장) | HTML에만 있음 | 빼도 되는지 |
| 언어 선택 | HTML에만 있음 | 기본 언어를 영어로 고정할지 |

- 웹 셸 없이 실행하면 사용자는 수면만 보게 돼요. 시작용 현이나 예시 연주가 없으면 첫 화면에서 무엇을 해야 하는지 알기 어려워요. "경험의 깊이" 10점에 직접 영향을 줘요.
- Realm 게시가 필수라서 [janhyang.yeonseong.dev](https://janhyang.yeonseong.dev/)는 보조 링크로만 쓸 수 있어요. [YouTube 데모](https://youtu.be/m9J3eBIOgbY)는 영상 요건에 맞춰 다시 녹화할지 정해야 해요.
- 지금은 대부분 `.as` 스크립트와 CLI로 만들어져 있어요. Human touch를 얻으려면 Rive Editor에서 직접 다듬은 부분이 필요해요.
- `Medium.setup`은 GPU가 없으면 실패해요. rive.to 플레이어가 WebGPU를 지원하는지는 아직 확인하지 않았어요. Realm 사이트 자체는 Rive wasm 스크립트 모듈을 불러요.

## 일정

| 작업 | 기간(한국 시간) |
| --- | --- |
| 토스 앱 정보 검수 결과 | 12/3~12/9 (3~7영업일 예상 범위) |
| 규칙 확인, 제출 형식 결정 | 12/7~12/8 |
| 도크 기능 캔버스로 이전 | 12/9~12/12 |
| 영상, 설명 준비 | 12/12~12/13 |
| 제출 목표 | 12/14 |
| **마감** | **12/16 16:59** |

Realm 게시가 필수라서 캔버스로 옮기는 작업(12/9\~12/12)은 빼면 안 돼요. 이 작업은 Rive Editor에서 직접 해야 Human touch 점수도 함께 챙길 수 있어요. 스태프 검토 기간이 따로 안내되지 않았으니 Realm 제출은 늦어도 12/14에 끝내고, 소셜 게시와 Contra 글은 그 뒤에 올려요. 토스 검수가 진행 중이라 콘솔에서 이름을 바꾸는 건 검수 결과가 나온 뒤로 미루는 게 안전해요.

## 확인할 것과 출처

- [x] 전체 규칙 읽기: 제출물, 심사 기준, 복수 출품
- [x] Rive CLI로 테스트 publish해서, rive.to 플레이어에서 오디오와 WebGPU 수면이 동작하는지 확인: 2026-12-08 CLI 1.12로 확인했어요. 데스크톱과 폰 터치 모두 isolated이고, 소리, 수면, 캔버스 도크가 동작해요([realm-plan.md](realm-plan.md))
- [ ] Rive 계정으로 Realm에 로그인하고 제출 양식 확인: 2026-12-08에 로그인 없이 열면 "Your Library"만 보여서, 양식은 로그인한 본인만 확인할 수 있어요
- [ ] 이용약관과 로열티 조건 확인(로열티는 "Coming soon"): 2026-12-08에 가이드라인을 다시 읽었고 내용은 위와 같아요. "terms & conditions"는 로그인하지 않으면 열리지 않아서, Contra에 로그인해 직접 확인해야 해요
- [x] 출품작 이름 결정: 2026-12-07에 Ripplestring(한국어 물결현)으로 바꿨어요
- [x] 소셜 게시 채널(X, LinkedIn, Instagram) 정하기: 2026-12-08에 X로 정했어요. 글 초안은 [realm-submission.md](realm-submission.md)에 있어요

출처

- [Rive Realm Challenge Guidelines (Contra)](https://contra.com/community/topic/riverealmchallenge/guidelines): 마감, 제출물, 심사 기준, 소셜 게시, 상금. 2026-12-07에 로그인하지 않고 브라우저에서 읽었어요.
- [Submit to Rive Realm](https://rive.app/realm?view=make): CLI publish, rive.to 링크, 스태프 검토, 로열티, 컨트롤 표시.
