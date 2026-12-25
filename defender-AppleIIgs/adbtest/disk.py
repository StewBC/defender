"""Package the standalone S16 for Finder and for automatic GS/OS startup."""

from pathlib import Path
import shutil
import subprocess
import sys
import tempfile


def build(stage, floppy):
    volume = "ADB.TEST" if floppy else "ADB.BOOT"
    image = stage / ("adbtest.po" if floppy else "adbtest.2mg")

    def run(command, *args):
        result = subprocess.run([sys.argv[1], command, image, *args], check=True,
                                stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        if any(line.lstrip().startswith(("Error ", "Error,", "Error:")) for line in result.stdout.splitlines()):
            raise SystemExit(result.stdout)
        return result.stdout

    if floppy:
        run("CREATEVOLUME", volume, "800KB")
    else:
        shutil.copyfile("appleIIgs/gsos-template.2mg", image)
        run("RENAMEVOLUME", volume)
        # Let Finder lay out the new application alongside the system files.
        run("DELETEFILE", f"/{volume}/Finder.Data")
        startup = stage / "SetStart.data#5A0004"
        path = f":{volume}:ADBTEST".encode("ascii")
        startup.write_bytes(len(path).to_bytes(2, "little") + path)
        run("REPLACEFILE", f"/{volume}/System", startup)

    app = stage / "ADBTEST#B3DB03"
    shutil.copyfile("obj/adb/ADBTEST", app)
    run("ADDFILE", "/" + volume, app)
    if "ADBTEST" not in run("CATALOG"):
        raise SystemExit(f"Missing application on {volume}")
    dest = Path("dist") / image.name
    image.replace(dest)
    print(dest)


if __name__ == "__main__":
    Path("dist").mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(dir=Path("dist").resolve()) as tmp:
        build(Path(tmp), True)
        build(Path(tmp), False)
