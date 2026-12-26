"""Exercise the interactive guest transport with the stock Kindle app."""
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time

from host import W, H, boot


def settled(proc, frame, previous):
    deadline = time.monotonic() + 60
    stamp = previous
    while time.monotonic() < deadline:
        if proc.poll() is not None:
            raise RuntimeError('Guest exited before completing the reader test')
        if frame.exists():
            current = frame.stat().st_mtime_ns
            if current != stamp:
                stamp = current
                changed = time.monotonic()
            elif stamp != previous and time.monotonic() - changed > 3:
                return stamp, frame.read_bytes().split(b'\n', 1)[1]
        time.sleep(.1)
    raise TimeoutError('No settled frame after reader action')


def check(folder):
    (folder / 'panel').write_text('Fast 120 0 0 0')
    proc = subprocess.Popen([sys.executable, '-B', '-u', 'tooling/emulator/host.py'],
                            env=dict(os.environ, INK_SESSION=str(folder)), stdin=subprocess.PIPE)
    try:
        stamp = None
        bodies = []
        for name, tap in [('file-manager', None), ('page1', '420 380'),
                          ('page2', '1050 800'), ('back', '150 800')]:
            if tap:
                proc.stdin.write((tap + '\n').encode())
                proc.stdin.flush()
            stamp, pixels = settled(proc, folder / 'frame', stamp)
            if len(pixels) != W * H:
                raise ValueError('Invalid frame size')
            (boot / f'{name}.pgm').write_bytes(f'P5\n{W} {H}\n255\n'.encode() + pixels)
            bodies.append(pixels[120*W:-120*W])
            print('Captured', name, flush=True)
        browser, first, second, back = bodies
        if first != back or browser in (first, second) or first == second or any(
                body.count(b'\x00') < 10000 for body in (first, second)):
            raise RuntimeError('Reader page transition or return failed')
        print('PASS: opened document, advanced and returned to identical page body')
    finally:
        proc.terminate()
        proc.wait(timeout=20)


if __name__ == '__main__':
    with tempfile.TemporaryDirectory() as session:
        check(Path(session))
