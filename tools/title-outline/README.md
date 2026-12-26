# 제목 외곽선 생성기

`rive/scene.rml`의 `Title` 아트보드에 있는 "Ripplestring" 글자는 폰트를 싣지 않으려고 외곽선(`PointsPath`)으로 바꿔 넣었어요. 폰트를 실으면 웹과 토스 `.riv`까지 약 200KB 커지기 때문이에요.

글자나 크기를 바꿀 때는 이렇게 다시 만들어요.

```bash
python3 -m venv .venv && .venv/bin/pip install uharfbuzz fonttools
.venv/bin/python tools/title-outline/gen.py <Lora-Regular.ttf> Ripplestring 40 1.5 0 0.3 > /tmp/word.xml
```

- 인자 순서: 폰트 파일, 글자, 크기(pt), 자간(pt), x 이동, y 이동.
- 출력된 `PointsPath` 묶음으로 `scene.rml`의 `<Shape name="Word" id="0:502">` 안쪽을 바꿔요. `Fill`은 그대로 둬요.
- 폰트: Lora(SIL Open Font License 1.1). https://fonts.google.com/specimen/Lora 에서 받아요. 외곽선만 싣기 때문에 폰트 파일은 저장소에 두지 않아요.
