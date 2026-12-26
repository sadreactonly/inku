"""Drive the real Ink simulator display bridge after running simulate.sh."""
import os
from pathlib import Path
from subprocess import PIPE, Popen
from tempfile import TemporaryDirectory
from time import monotonic, sleep

ROOT = Path(__file__).resolve().parents[3]
OUT = ROOT / "build/ink_mupdf"
WIDTH, HEIGHT = 1272, 1696


def verify(book, directory):
    frame = directory / "frame"
    env = dict(os.environ, INK_SESSION=str(directory), INK_PDF=str(OUT / book),
               INK_FONT=str(ROOT / "packages/ink_ui/native/assets/Roboto-Regular.ttf"))
    with Popen(["dart", "-DINK_BRIDGE=./build/simulator/libink.dylib",
                "packages/ink_mupdf/example/viewer.dart"], cwd=ROOT, env=env, stdin=PIPE) as app:
        def tap(x, y):
            app.stdin.write(f"{x} {y}\n".encode())
            app.stdin.flush()

        def settled(previous=None):
            deadline = monotonic() + 15
            while app.poll() is None and monotonic() < deadline:
                if frame.exists():
                    stamp = frame.stat().st_mtime_ns
                    if stamp != previous:
                        sleep(0.35)
                        if stamp == frame.stat().st_mtime_ns:
                            rect, pixels = frame.read_bytes().split(b"\n", 1)
                            assert len(pixels) == WIDTH * HEIGHT
                            return stamp, tuple(map(int, rect.split())), pixels
                sleep(0.02)
            raise RuntimeError("Viewer did not settle")

        def disabled(x, stamp):
            tap(x, 1630)
            sleep(0.35)
            assert frame.stat().st_mtime_ns == stamp

        try:
            stamp, _, original = settled()
            assert min(original[750 * WIDTH:1100 * WIDTH]) < 128
            if book == "Ink sample.pdf":
                disabled(200, stamp)
                for x in (1060, 200):
                    tap(x, 1630)
                    stamp, rect, pixels = settled(stamp)
                    assert rect[1] > 0 and rect[1] + rect[3] <= HEIGHT
                    assert pixels[:rect[1] * WIDTH] == original[:rect[1] * WIDTH]
                    assert (pixels == original) == (x == 200)
                    print("Page turn refresh", rect)
                    disabled(x, stamp)
            tap(1040, 115)
            assert app.wait(timeout=10) == 0
            return original
        finally:
            if app.poll() is None:
                app.terminate()


if __name__ == "__main__":
    screens = []
    for name in ("Ink sample.pdf", "locked.pdf", "invalid.pdf"):
        with TemporaryDirectory(dir=OUT) as tmp:
            screens.append(verify(name, Path(tmp)))
    assert len(set(screens)) == 3
    print("Viewer navigation, idle, disabled edges, close and distinct error screens passed")
