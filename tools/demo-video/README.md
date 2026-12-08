# 데모 영상 초안 만들기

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
