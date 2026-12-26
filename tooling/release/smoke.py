"""Exercise the packaged SDK and a real simulator restart in a temporary project."""
import os
from pathlib import Path
import subprocess
import tempfile
import time

release = Path(__file__).resolve().parents[2] / 'build/release'
archive = 'inku-macos-arm64.zip'
subprocess.run(['shasum', '-a', '256', '-c', archive + '.sha256'], cwd=release, check=True)
with tempfile.TemporaryDirectory(prefix="Inku SDK's test ") as folder:
    root = Path(folder)
    subprocess.run(['ditto', '-x', '-k', release / archive, root], check=True)
    sdk = root / 'inku'
    env = dict(os.environ, TMPDIR=folder + '/', PATH=f'{sdk}/bin:/usr/bin:/bin',
               PUB_CACHE=str(root / 'pub-cache'))
    project = root / 'my_reader'
    for args in [['doctor'], ['devices'], ['create', 'my_reader']]:
        subprocess.run(['inku', *args], env=env, cwd=root, check=True)
    subprocess.run([project / 'ink', 'doctor'], env=env, cwd=root, check=True)
    subprocess.run([sdk / 'dart-sdk/bin/dart', 'analyze', 'bin'], env=env, cwd=project, check=True)

    sessions = Path(tempfile.gettempdir())
    existing = set(sessions.glob('ink-*/frame'))

    def frame(previous=None):
        for _ in range(200):
            for path in set(sessions.glob('ink-*/frame')) - existing:
                if path == previous:
                    continue
                header, pixels = path.read_bytes().split(b'\n', 1)
                assert header == b'0 0 1272 1696', header
                assert len(pixels) == 1272 * 1696 and min(pixels) < 128
                return path, pixels
            if process.poll() is not None:
                raise RuntimeError('Simulator exited before first frame')
            time.sleep(.1)
        raise TimeoutError('No simulator frame')

    process = subprocess.Popen(['inku', 'run'], env=env, cwd=project)
    try:
        first, before = frame()
        entry = project / 'bin/main.dart'
        entry.write_text(entry.read_text().replace('int count = 0;', 'int count = 42;'))
        _, after = frame(first)
        assert before != after
        print('PASS: new app rendered and changed after save')
    finally:
        if process.poll() is None:
            process.terminate()
        process.wait(timeout=10)
