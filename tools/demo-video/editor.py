"""Export a standalone Editor copy and check it without CLI defines."""
from pathlib import Path
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "rive"
OUT = SOURCE / "build"


def rive(*args):
    subprocess.run(["rive", *args], cwd=ROOT, check=True)


def export():
    OUT.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp:
        project = Path(tmp) / "Ripplestring"
        project.mkdir()
        for pattern in ("*.as", "*.wgsl", "*.rml"):
            for source in SOURCE.glob(pattern):
                shutil.copyfile(source, project / source.name)
        # The original file binding belongs to the shared web/Realm source.
        # No push or page binding is needed for a local Editor copy.
        config = (SOURCE / "rive.yaml").read_text().split("\npush:", 1)[0]
        (project / "rive.yaml").write_text(config + "\n")
        main = project / "main.as"
        code = main.read_text()
        start = code.index("/// True in the build made with --define=STANDALONE_UI")
        end = code.index("export class Main", start)
        # CLI defines are not preserved by an Editor round trip.
        main.write_text(code[:start] + """// Editor copy of the Realm instrument.
export function standaloneUi(): bool {
    return true;
}

""" + code[end:])
        rev = Path(tmp) / "Ripplestring.rev"
        rive(project, f"--rev={rev}")
        check = Path(tmp) / "roundtrip"
        rive("create", check, f"--from-rev={rev}")
        rive(check, "--test")
        for size in ("390x844", "1280x720"):
            shot = OUT / f"Realm-{size}.png"
            options = [f"--viewport={size}", "--advance=100"]
            rive(SOURCE, "--define=STANDALONE_UI", *options, f"--screenshot={shot}")
            result = subprocess.run(
                ["rive", check, *options, f"--screenshot={project / 'check.png'}", f"--compare={shot}"],
                check=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True,
            )
            print(result.stdout)
            if "pixels differ (0 of " not in result.stdout:
                raise RuntimeError(f"Editor copy does not match at {size}")
        shutil.copyfile(rev, OUT / rev.name)


if __name__ == "__main__":
    export()
