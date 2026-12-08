import sys
FPS=30; STEP=2  # 60fps sim frames per video frame
ev={}  # video frame -> list of pointer events
t=0
def at(f,e): ev.setdefault(f,[]).append(e)
def sec(s): return int(round(s*FPS))
cur=0
def wait(s):
    global cur; cur+=sec(s)
def drag(x1,y1,x2,y2,frames):
    global cur
    at(cur,f"down@{x1},{y1}")
    for i in range(1,frames+1):
        at(cur+i,f"move@{x1+(x2-x1)*i/frames:.0f},{y1+(y2-y1)*i/frames:.0f}")
    at(cur+frames+1,f"up@{x2},{y2}"); cur+=frames+2
def click(x,y):
    global cur
    at(cur,f"move@{x},{y}"); at(cur+1,f"down@{x},{y}"); at(cur+3,f"up@{x},{y}"); cur+=4
wait(1.6)
drag(300,210,980,190,22); wait(0.5)
drag(360,360,920,370,22); wait(0.5)
drag(430,500,850,500,18); wait(0.6)
drag(640,200,640,250,14); wait(1.4)
drag(640,365,640,420,14); wait(1.2)
drag(640,500,640,540,12); wait(1.6)
click(606,648); wait(1.2)
click(538,648); wait(6.0)
click(674,648); wait(0.6)
for x,y in [(640,200),(640,365),(640,500),(500,365),(780,200),(640,500),(640,365),(640,200)]:
    click(x,y); wait(0.25)
click(742,648); wait(0.5)
for x,y in [(640,500),(640,365),(640,200),(640,365)]:
    click(x,y); wait(0.3)
click(742,648); wait(0.5)
for x,y in [(640,200),(700,365),(560,500)]:
    click(x,y); wait(0.35)
wait(2.0)
total=cur
mode=sys.argv[1]
if mode=="commands":
    print("viewport 1280x720")
    for f in range(total):
        for e in ev.get(f,[]): print(f"pointer {e}")
        print(f"advance {STEP}"); print(f"screenshot {sys.argv[2]}/{f:05d}.png")
    print("quit")
else:
    args=[]; pend=0
    for f in range(total):
        if f in ev:
            if pend: args.append(f"--advance={pend}"); pend=0
            for e in ev[f]: args.append(f"--pointer={e}")
        pend+=STEP
    args.append(f"--advance={pend}")
    print("\n".join(args))
print(f"# frames {total}", file=sys.stderr)
