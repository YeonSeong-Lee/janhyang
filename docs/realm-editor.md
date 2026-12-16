# 물결현을 Rive Editor에서 다듬는 순서

**한 가지만 고친다면 [제목 아래 물결](#2-제목-아래에-직접-연주한-음의-잔향-그리기)을 추천합니다.** 직접 연주한 한 음이 어떤 모양으로 잦아드는지 관찰하고, 그 특징을 제목에 남겨 보세요.

12월 15일에 코드로 빗줄기를 세 획으로 바꾸고 원판의 불투명도를 높였습니다. 아래 버튼 이미지는 12월 14일의 변경 전 모습입니다. `rive/build/Realm-390x844.png`에서 새 모양을 볼 수 있습니다. 제출 글에는 Editor에서 직접 바꾼 부분만 손작업으로 적으세요.

## 작업 사본 열기

1. `rive/build/Ripplestring.rev`를 따로 복사해 원본을 보관하세요. 파일이 없으면 [Editor 사본 생성 방법](../tools/demo-video/README.md)을 참고하세요. 생성 스크립트를 다시 실행하면 같은 이름의 로컬 파일을 덮어씁니다.
2. [Rive의 백업 가져오기](https://rive.app/docs/editor/exporting/exporting-for-backup)를 지원하는 유료 플랜에서는 복사한 `.rev`를 File Browser의 작업 폴더로 끌어 놓으세요. 새 파일로 열립니다. 무료 플랜에서는 [별도 작업 사본 만들기](#무료-플랜에서-작업-사본-만들기)를 따라 하세요.
3. `main`을 재생해 잉어 두 마리와 하단 버튼 다섯 개가 보이는지 확인하세요. **처음 화면과 버튼을 누른 화면을 한 장씩** 남겨 두면 같은 장면으로 비교할 수 있어요.

모양은 **Design**, 키와 전환은 **Animate**에서 편집합니다. `Tab`으로 모드를 전환할 수 있어요. Animate에서 타임라인을 선택한 상태로 모양을 바꾸면 키가 생길 수 있습니다. [Rive의 모드 전환 안내](https://rive.app/docs/editor/animate-mode/animate-mode-overview)

## 1. 빗방울이 현에 닿는 순간 그리기

| ④ 수면 색 | ⑤ 빗방울 | ⑤ 누르는 중 | ⑤ 켜짐 |
| --- | --- | --- | --- |
| ![물방울 윤곽](assets/realm-editor/skin-2x.png) | ![두 빗줄기와 현](assets/realm-editor/rain-2x.png) | ![눌려서 작아진 원판](assets/realm-editor/rain-press-2x.png) | ![켜진 빛 테두리](assets/realm-editor/rain-on-2x.png) |

**선택 경로** `DockButton → Icon Rain → Rain on a string` · [현재 경로와 선 굵기](../rive/scene.rml#L876)

1. Animate에서 `Show Rain`과 `Show Skin`을 번갈아 보세요. 기본 화면에는 재생 삼각형만 보일 수 있습니다. Design으로 돌아와 Hierarchy에서 `String` 경로를 선택하고 `Enter`로 [점 편집](https://rive.app/docs/editor/fundamentals/edit-vertices)을 엽니다.
2. `String`의 양 끝은 유지하고, 가운데 꺾인 점을 가운데 빗줄기 끝 바로 아래로 옮겨 보세요. 지금은 직선으로 이어진 점입니다. Inspector에서 이 점만 `Asymmetric`으로 바꾸고 왼쪽 손잡이를 오른쪽보다 길게 당겨 보세요. 현이 방울 아래에서 살짝 휘는 정도가 좋습니다.
3. `Centre drop`을 현에 거의 닿은 짧은 점으로 바꿔 보고, `Left drop`과 `Right drop`은 기울기를 유지해 보세요. 기존 굵기 2와 둥근 끝을 출발점으로 삼으세요. 네 번째 버튼의 물방울 윤곽은 유지합니다.

**확인** 실제 크기인 56×56에서 두 아이콘을 나란히 봅니다. 다섯 번째 버튼에서 방울과 현 사이의 틈이 남고, 켰을 때도 빛 테두리 안에서 세 획이 구분되면 충분합니다.

## 2. 제목 아래에 직접 연주한 음의 잔향 그리기

![현재 Intro 120프레임의 제목과 물결](assets/realm-editor/title.png)

**선택 경로** `Title → Lockup → Ripple → Wave` · [현재 물결](../rive/scene.rml#L652) · [Intro 키](../rive/scene.rml#L727)

1. 먼저 `main`에서 현 한 줄을 당겼다가 놓으세요. 처음 크게 흔들리는 부분과 마지막에 가늘게 남는 떨림을 관찰합니다.
2. `Title`에서 Animate의 `Intro`를 **120프레임**에 맞추면 선 전체를 볼 수 있어요. 0프레임에는 제목이 투명하고 선의 시작점과 끝점이 겹칩니다.
3. Design에서 `Wave`를 선택하고 `Enter`를 누르세요. 57개 점 중 가운데 봉우리와 양옆의 굴곡부터 다듬습니다. 지금은 좌우가 대칭입니다. 한쪽은 빨리 잦아들고 반대쪽은 작은 떨림이 한 번 더 남게 그려 보세요. 양 끝의 투명한 그라데이션과 `Word` 글자 외곽선은 유지합니다.
4. Animate로 돌아와 `Ripple → Stroke → Draw`의 [Trim 시작·끝 값](https://rive.app/docs/editor/manipulating-shapes/trim-path)을 확인하세요. 선 모양을 바꾸면 길이의 중간점도 움직입니다. 선이 글자 한가운데에서 퍼져 보이는지 36~120프레임을 천천히 재생해 보세요.

**확인** 제목이 작아지는 세로 화면에서 물결이 글자의 아래쪽과 닿지 않고, 첫 현을 그을 때 시선이 자연스럽게 연주 위치로 옮겨 가는지 봅니다.

> **Design에서 선이 안 보일 때** 작업 사본에서만 잠시 `Lockup` 불투명도를 100%로 올리고 `Draw`를 시작 0%, 끝 100%로 펼쳐 보세요. 편집 후 기본값은 불투명도 0%, 시작과 끝 각각 50%로 돌려놓습니다. 버튼도 필요하면 `Icon Phrase`와 `Icon Rain`의 불투명도를 잠시 바꾸고, 작업 후 각각 100%와 0%로 복원하세요.

## 3. 연주하면서 걸리는 전환만 조정하기

아래는 현재 파일의 값과 비교용 제안입니다. 한 번에 한 항목씩 바꾸고, 실제 연주에서 차이가 분명한 것만 남기세요.

| 느껴지는 문제 | Animate에서 찾을 곳 | 먼저 시험할 변경 |
| --- | --- | --- |
| 첫 음을 냈는데 제목에 계속 시선이 간다 | [`Title Machine → Presence → Intro → Gone`](../rive/scene.rml#L785) | `quiet = true`인 전환만 700ms에서 500ms로 줄여 봅니다. 손대지 않았을 때 `Intro`가 330프레임까지 재생되는 경로는 유지합니다. |
| 버튼 밖에서 손을 뗐는데 눌린 모양이 오래 남는다 | [`Button Machine → Look`](../rive/scene.rml#L985) | `Press → Rest`를 220ms에서 160ms로 줄여 보세요. 포인터가 버튼 위에 남을 때의 `Press → Hover`는 140ms입니다. 두 경우를 따로 확인합니다. |
| 빗방울을 껐는데 켜져 있는 것처럼 보인다 | [`Button Machine → Lit`](../rive/scene.rml#L1056) | `On → Off`를 360ms에서 240ms로 줄여 보세요. `Off → On`은 이미 240ms입니다. 재생·누르기 연주 버튼도 같은 전환을 씁니다. |

### 연결을 유지할 곳

- [`DockButton`](../rive/dock.as#L21) 하나를 다섯 번 사용합니다. `icon` 값은 왼쪽부터 0 재생, 1 화음, 2 누르기 연주, 3 수면 색, 4 빗방울입니다. `Icon`은 그림 선택, `Look`은 원판, `Lit`은 켜짐 테두리를 담당합니다. 한 아이콘의 모양을 다듬을 때는 해당 그룹 안에서 작업하세요.
- [`main → Root → Instrument`](../rive/scene.rml#L8)의 `title`과 `dockButton` 연결, `Title`의 `quiet`, `DockButton`의 `icon`, `hover`, `down`, `on` 속성 이름을 유지하세요. [버튼의 터치 영역](../rive/dock.as#L89)은 코드에서 계산하므로 그림을 키워도 터치 범위는 그대로입니다.
- [잉어 무늬](../rive/brocade.as), [꼬리의 박자 반응과 재생 버튼 주위의 음표 점](../rive/pond.as), [수면과 달빛](../rive/show.wgsl)은 실행할 때 코드로 그립니다. 이 작업에서는 연주 화면을 확인할 때만 살펴보면 됩니다.

## 마무리와 출품 기록

- [ ] `main`을 새로 시작해 한 번은 그대로 기다리고, 한 번은 제목이 보이는 동안 첫 현을 긋습니다. 두 경우 모두 제목이 사라진 뒤 다시 나타나지 않는지 확인합니다.
- [ ] ④로 수면 색을 바꾼 뒤 ⑤로 비를 켰다 끕니다. ⑤를 누른 채 밖으로 옮겨 손을 떼면 비의 상태가 바뀌지 않아야 합니다.
- [ ] ②로 현을 놓고 ③을 켜서 같은 현을 두 번 두드린 뒤 ①을 누릅니다. 잉어의 꼬리가 박자에 반응하고 재생 버튼 둘레의 기록 점이 빛에 묻히지 않는지 봅니다.
- [ ] 가로 1280×720과 세로 390×844에서 같은 장면의 전후를 남깁니다. 320×568에서도 버튼 사이가 구분되는지 확인합니다.
- [ ] 아래 한 줄을 실제로 바꾼 항목마다 채우고, [출품 초안 3절](realm-submission.md)에 직접 편집한 부분과 코드·AI 지원 범위를 구분해 적습니다.

| 편집한 경로 | 바꾸기 전 문제 | 직접 고친 점과 이유 | 확인한 화면과 전후 캡처 |
| --- | --- | --- | --- |
| | | | |

## 무료 플랜에서 작업 사본 만들기

이미 최신 단독판이 Editor에 있으면 그 파일을 복제해 작업하면 됩니다. 로컬 `.rev`만 있다면 저장소 루트에서 아래 두 명령으로 **새 작업 폴더**를 만들고 검증합니다. 같은 이름의 폴더가 이미 있으면 새 이름을 고르세요.

```sh
rtk proxy rive create ../Ripplestring-Editor --from-rev=rive/build/Ripplestring.rev
rtk proxy rive ../Ripplestring-Editor --verify
```

이 두 단계는 로컬에서 끝납니다. Rive 계정에 사본을 올릴 때만 로그인 후 `rtk proxy rive push ../Ripplestring-Editor`를 실행해 작업할 프로젝트를 선택합니다. 첫 업로드 전에 새 폴더의 `rive.yaml`에 기존 `push.fileId` 연결이 없는지 확인하세요. [첫 push는 새 파일을 만들고 이후에는 같은 파일을 갱신합니다](https://rive.app/docs/cli/getting-started). [월간 사용량](https://rive.app/pricing)에 포함됩니다.

### 편집본 보존

Editor에서 수정한 내용은 원본 저장소에 자동으로 반영되지 않습니다. `rtk proxy rive create ../Ripplestring-Edited --from-remote-file`을 실행하고 방금 편집한 파일을 선택하면 새 폴더에 사본을 받을 수 있습니다.

[작업 사본의 `main.as`](../tools/demo-video/editor.py#L32)는 단독판이 항상 켜져 있습니다. 공용 소스에 반영할 때는 편집한 컴포넌트와 전환만 비교해 옮기세요. 제출할 파일과 영상 양쪽에 수정한 아이콘과 물결이 보이는지 확인하면 끝입니다.
