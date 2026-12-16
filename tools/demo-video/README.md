# 데모 영상 초안 만들기

현재 Realm 단독판은 저장소 루트에서 `rtk proxy python3 tools/demo-video/realm.py`로 렌더합니다. Rive CLI와 FFmpeg가 필요합니다. 60fps 영상과 같은 입력으로 합성한 소리를 `rive/build/Ripplestring.mp4`에 저장합니다. 추가로 `rive/build/Koi-rhythm.mp4`에 720×720 짧은 영상을 만들어요. 기본 모드에서 여섯 음을 두드리고 재생 중 화음을 바꾼 뒤 잉어가 현을 건드리는 장면입니다. 기존에 같은 이름이 있으면 덮어씁니다.

오디오만 추출할 때는 `--define=AUDIO_ONLY`로 매 프레임 현의 진동을 계산합니다. 일반 빌드는 그리기 단계에서 같은 계산을 하므로 이 옵션을 빼세요.

시연에 쓰는 음은 악기 자체에서 합성합니다. 영상에서만 10dB 올리고, 세 장면이 끝날 때 각각 0.28초간 화면과 소리를 함께 줄입니다. 장면 간 배경음악은 없습니다. 영어와 한국어 자막은 플레이어에서 선택할 수 있습니다. 자막 트랙을 지원하지 않는 서비스에는 같은 폴더의 SRT 파일을 별도로 올리세요. 표지는 `rive/build/Ripplestring-cover.png`에 저장합니다.

## Rive Editor용 사본

저장소 루트에서 `rtk proxy python3 tools/demo-video/editor.py`를 실행하면 `rive/build/Ripplestring.rev`와 가로·세로 스크린샷 두 장을 생성합니다. Rive CLI 로그인이 필요합니다. 게시하거나 연결된 원격 파일을 변경하지 않습니다.

CLI 빌드 상수는 Editor 사본을 다시 소스로 변환했을 때 유지되지 않습니다. 이 스크립트는 임시 사본에서만 `standaloneUi()`를 켭니다. 내보낸 파일을 별도 프로젝트로 다시 변환하고 테스트한 뒤, 두 해상도에서 원본과 다른 픽셀이 하나라도 있으면 실패합니다.

작업할 때는 내보낸 파일을 복제해 두세요. 다시 실행하면 기존 산출물을 덮어씁니다. 이 사본에 한 Editor 수정은 원본 저장소에 자동으로 반영되지 않습니다. 출품 전에 편집한 사본과 저장소를 비교하고 의도한 변경만 옮기세요. 사본의 `standaloneUi()`를 웹 소스에 덮어쓰면 웹에 도크가 중복 표시됩니다.

## 이전 30fps 초안

Rive CLI만으로 Realm 빌드(`STANDALONE_UI`)의 데모 영상 초안을 만들어요. 화면과 소리를 같은 입력 순서로 따로 뽑은 뒤 합쳐요. 허용량은 쓰지 않아요.

```bash
D=/tmp/ripplestring-video; mkdir -p $D/frames
python3 tools/demo-video/timeline.py commands $D/frames > $D/cmd.txt
python3 tools/demo-video/timeline.py args > $D/args.txt
cd rive
rive . --define=STANDALONE_UI --commands=$D/cmd.txt                      # 프레임 PNG
rive . --define=STANDALONE_UI --viewport=1280x720 $(cat $D/args.txt) --render-audio=$D/audio.wav
```

`--pointer` 이벤트 하나가 60fps 한 프레임씩을 더 쓰기 때문에, 프레임마다 `(2 + 그 프레임의 이벤트 수) / 60`초씩 보여 줘야 소리와 맞아요. 그 계산과 합치는 명령은 아래와 같아요.

```bash
cd $D && python3 - <<'PY'
lines=open('cmd.txt').read().split('\n'); out=[]; n=0
for l in lines:
    if l.startswith('pointer'): n+=1
    elif l.startswith('screenshot'):
        out.append(f"file '{l.split(' ',1)[1]}'\nduration {(2+n)/60:.6f}"); n=0
out.append(out[-1].split('\n')[0]); open('concat.txt','w').write('\n'.join(out)+'\n')
PY
ffmpeg -f concat -safe 0 -i concat.txt -i audio.wav -vf "fps=30,format=yuv420p" -c:v libx264 -crf 18 -c:a aac -shortest ripplestring-demo-draft.mp4
```

이 영상은 헤드리스 렌더러로 만든 것이라 수면 잉크가 실제 브라우저보다 옅게 나와요. 최종 영상은 Editor 손작업 뒤에 실제 기기 화면을 녹화하는 쪽이 좋아요([realm-submission.md](../../docs/realm-submission.md)의 장면 목록 참고).
