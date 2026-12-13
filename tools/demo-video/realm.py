"""Render the Realm instrument and its own sound at 60 fps. No web publish."""
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "rive/build"
RIVE = ["rive", "rive", "--define=STANDALONE_UI", "--viewport=1280x720", "--release"]
FFMPEG = ["ffmpeg", "-loglevel", "error", "-y"]


def drag(x, y, dx, dy, length):
    yield f"down@{x},{y}"
    for frame in range(1, length - 1):
        u = frame / (length - 1)
        u = u*u*(3 - 2*u)
        yield f"move@{round(x + dx*u)},{round(y + dy*u)}"
    yield f"up@{x+dx},{y+dy}"


def tap(x, y=648):
    return [f"down@{x},{y}", None, None, None, f"up@{x},{y}"]


def pause(n):
    return [None] * n


def draw():
    yield from pause(46)
    yield from drag(248, 220, 720, -20, 40)
    yield from pause(10)
    yield from drag(608, 210, 0, 78, 24)
    yield from pause(64)
    yield from drag(400, 428, 480, 0, 34)
    yield from pause(14)
    yield from drag(700, 428, 0, -61, 21)
    yield from pause(84)
    yield from tap(640)
    yield from pause(12)
    yield from tap(510, 213)
    yield from pause(26)
    yield from tap(640, 428)
    yield from pause(65)


def refrain():
    yield from pause(20)
    yield from tap(572)
    yield from pause(23)
    yield from tap(640)
    yield from pause(18)
    for y, duration in [(120,30), (312,15), (504,45), (312,30), (504,15), (120,45)]:
        yield from tap(640, y)
        yield from pause(duration - 5)
    yield from tap(504)
    yield from pause(208)
    yield from tap(708)
    yield from pause(24)
    yield from tap(572)
    yield from pause(32)
    yield from tap(504)
    yield from pause(249)


def rain():
    yield from pause(15)
    yield from tap(776)
    yield from pause(173)
    yield from tap(708)
    yield from pause(148)
    yield from tap(708)
    yield from pause(25)
    yield from drag(132, 539, 480, 0, 37)
    yield from pause(141)
    yield from tap(776)
    yield from pause(9)
    yield from drag(350, 539, 0, 68, 20)
    yield from pause(90)


def render(folder, scene):
    folder.mkdir()
    events = list(scene())
    commands = []
    args = []
    idle = 0
    # Down, move and up each consume exactly one simulation tick. Avoid
    # 'click', which expands to three. Coalesce only the audio pass's waits.
    for frame, event in enumerate(events):
        if event:
            if idle:
                args.append(f"--advance={idle}")
                idle = 0
            args.append(f"--pointer={event}")
            commands.append(f"pointer {event}")
        else:
            idle += 1
            commands.append("advance 1")
        commands.append(f"screenshot {folder}/{frame:05}.png")
    args.append(f"--advance={idle}")
    script = folder / "commands.txt"
    script.write_text("\n".join(commands + ["quit", ""]))
    wav = folder / "sound.wav"
    subprocess.run([*RIVE, *args, f"--render-audio={wav}"], check=True)
    with (folder / "capture.log").open("w") as log:
        subprocess.run([*RIVE, f"--commands={script}"], stdout=log, stderr=log, check=True)
    if len(list(folder.glob("*.png"))) != len(events) or "err " in (folder / "capture.log").read_text():
        raise RuntimeError(f"Capture failed for {scene.__name__}")
    clip = folder / "clip.mov"
    end = len(events) / 60 - 0.28
    subprocess.run([*FFMPEG, "-framerate", "60", "-i", str(folder / "%05d.png"), "-i", wav,
                    "-vf", f"fade=t=out:st={end}:d=0.28,format=yuv420p",
                    "-af", f"afade=t=out:st={end}:d=0.28", "-c:v", "libx264", "-crf", "16",
                    "-c:a", "pcm_s24le", clip], check=True)
    return clip


def finish(movie):
    """Add optional captions without painting over the dock."""
    captions = Path(__file__).resolve().parent
    subprocess.run([*FFMPEG, "-i", movie,
                    "-i", captions / "Ripplestring.en.srt", "-i", captions / "Ripplestring.ko.srt",
                    "-map", "0:v", "-map", "0:a", "-map", "1:s", "-map", "2:s",
                    "-c", "copy", "-c:s", "mov_text", "-metadata:s:s:0", "language=eng",
                    "-metadata:s:s:1", "language=kor", "-disposition:s:0", "0", "-disposition:s:1", "0",
                    "-metadata", "title=Ripplestring (물결현)", "-movflags", "+faststart",
                    OUT / "Ripplestring.mp4"], check=True)
    subprocess.run([*RIVE, "--advance=64", "--pointer=click@504,648", "--advance=6",
                    f"--screenshot={OUT / 'Ripplestring-cover.png'}"], check=True)


if __name__ == "__main__":
    OUT.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp:
        folder = Path(tmp)
        with ThreadPoolExecutor(max_workers=3) as pool:
            jobs = [pool.submit(render, folder / scene.__name__, scene) for scene in (draw, refrain, rain)]
            clips = [job.result() for job in jobs]
        playlist = folder / "clips.txt"
        playlist.write_text("".join(f"file '{path}'\n" for path in clips))
        subprocess.run([*FFMPEG, "-f", "concat", "-safe", "0", "-i", playlist, "-c:v", "copy",
                        "-af", "volume=10dB", "-c:a", "aac", "-b:a", "192k", "-movflags", "+faststart",
                        folder / "master.mp4"], check=True)
        finish(folder / "master.mp4")
