"""Connect QEMU's serial stream to the Mac simulator's frame and tap transport."""
import os
from pathlib import Path
import signal
import subprocess
import sys
import threading
import time
import uuid
import zlib
from panel import Panel, Settings

W, H = 1272, 1696
kernel = os.environ.get('INK_KERNEL', 'amazon')
if kernel not in ('amazon', 'debian'):
    raise ValueError('Unknown kernel')
ko = os.environ.get('INK_APP') == 'koreader'
boot = Path('build/emulator', kernel + ('-koreader' if ko else '')).resolve()


def frames(stream):
    pixels = bytearray(b'\xff' * (W * H))
    booted = False
    for line in stream:
        if line.startswith(b'Linux ') and b'armv7l' in line:
            expected = b'5.15.41-ink-virt' if kernel == 'amazon' else b'-armmp'
            if expected not in line:
                raise RuntimeError('Unexpected guest kernel: ' + line.decode(errors='replace'))
            booted = True
        if line.startswith(b'INK_EXIT '):
            if not booted:
                raise RuntimeError('Missing guest kernel identification')
            status = int(line.split()[1])
            if status:
                raise RuntimeError(f'Guest app exited with {status}')
            return
        if not line.startswith(b'INK_RECT '):
            print(line.decode(errors='replace').rstrip(), flush=True)
            continue
        x, y, w, h, count, marker, waveform, mode, flags, gray, fast = map(int, line.split()[1:])
        if not (0 < w <= W and 0 < h <= H and 0 <= x <= W-w and
                0 <= y <= H-h and 0 < count <= W*H+4096):
            raise ValueError('Invalid guest refresh bounds')
        packet = stream.read(count)
        data = zlib.decompress(packet)
        if len(packet) != count or len(data) != w*h:
            raise ValueError('Incomplete guest frame')
        for i in range(h):
            start = (y+i)*W+x
            pixels[start:start+w] = data[i*w:(i+1)*w]
        yield (x, y, w, h), bytes(pixels), marker, waveform, mode, flags, gray, fast
    raise RuntimeError('QEMU stopped without a guest exit status')


def main():
    test = sys.argv[1:] == ['--test']
    folder = None if test else Path(os.environ['INK_SESSION'])
    name = 'ink-arm-' + uuid.uuid4().hex
    cmd = ['docker', 'run', '--rm', '-i', '--name', name, '--network', 'none',
           '-v', f'{boot}:/boot:ro', 'ink-arm-linux', 'qemu-system-arm',
           '-M', 'virt,highmem=off', '-cpu', 'cortex-a15', '-m', '512' if ko else '256',
           '-kernel', '/boot/zImage' if kernel == 'amazon' else '/kernel', '-initrd', '/boot/initramfs.gz',
           '-append', f'console=ttyAMA0 loglevel=1 panic=1 inkepoch={int(time.time())}' + (' inkcheck' if test else ''), '-display', 'none',
           '-serial', 'stdio', '-monitor', 'none', '-nic', 'none', '-no-reboot']
    proc = subprocess.Popen(cmd, stdin=subprocess.PIPE, stdout=subprocess.PIPE)

    lock = threading.Lock()

    def send(data):
        with lock:
            proc.stdin.write(data)
            proc.stdin.flush()

    def forward():
        try:
            with os.fdopen(os.dup(0), 'rb') as source:
                for tap in source:
                    send(tap)
            send(b'-1 -1\n')
        except (BrokenPipeError, ValueError):
            pass

    def stop(*_):
        raise SystemExit(0)

    signal.signal(signal.SIGTERM, stop)
    signal.signal(signal.SIGALRM, lambda *_: sys.exit('Guest timeout'))
    signal.alarm(90 if ko else 45)
    if not test:
        threading.Thread(target=forward, daemon=True).start()
    try:
        taps = [b'810 1050\n'] * 10 + [b'450 1050\n', b'640 1280\n', b'1050 120\n']
        boxes = []
        snapshots = []
        panel = Panel(W, H)

        def publish(box, pixels, wave, ms):
            if test:
                return
            tmp = folder / 'pending'
            header = ('%d %d %d %d %s %d\n' % (*box, wave, ms)).encode()
            tmp.write_bytes(header + pixels)
            tmp.replace(folder / 'frame')

        for box, image, marker, waveform, mode, flags, gray, fast in frames(proc.stdout):
            if test:
                settings = Settings(waveform='Fast' if snapshots and os.environ.get('INK_FAST') == '1' else 'Auto')
            else:
                signal.alarm(0)
                wave, delay, ghost, clean, flash = (folder / 'panel').read_text().split()
                settings = Settings(wave, int(delay), int(ghost), int(clean), flash == '1')
            panel.refresh(box, image, waveform, mode, settings, publish, flags=flags,
                          night=gray == 2, guest_fast=bool(fast & 1))
            send(f'done {marker}\n'.encode())
            if test:
                print('Refresh', box, flush=True)
                if not snapshots and box == (0, 0, 1, 1):
                    panel = Panel(W, H)  # Discard the ABI probe before the app starts.
                    continue
                boxes.append(box)
                snapshots.append(image)
                if taps:
                    proc.stdin.write(taps.pop(0))
                    proc.stdin.flush()
        if proc.wait(timeout=5):
            raise RuntimeError('QEMU failed')
        if test:
            full = (0, 0, W, H)
            if (len(snapshots) != 14 or boxes[0] != full or boxes[-1] != full
                    or full in boxes[1:-1] or len(set(snapshots[:11])) != 11
                    or snapshots[11] != snapshots[9] or snapshots[12] != snapshots[0]
                    or snapshots[13] != b'\xff' * (W * H)):
                raise RuntimeError('Counter sequence or refresh coverage failed')
            print('PASS: original package, 0–10, decrement, reset, restoration and shutdown')
    finally:
        signal.alarm(0)
        if proc.poll() is None:
            subprocess.run(['docker', 'rm', '-f', name], stdout=subprocess.DEVNULL,
                           stderr=subprocess.DEVNULL, timeout=8)
            proc.terminate()
            proc.wait(timeout=5)


if __name__ == '__main__':
    main()
