"""Compare all captured frames, allowing JPEG IDCT rounding differences."""
from pathlib import Path
import sys

root = Path(sys.argv[1])
header = b"P5\n1272 1696\n255\n"
maximum = 0
for step in [0, 1, *range(23, 37)]:
    name = f"page{step}.pgm"
    before, after = [(root / app / name).read_bytes() for app in ("baseline", "ink")]
    if not all(frame.startswith(header) and len(frame) == len(header) + 1272*1696
               for frame in (before, after)):
        raise ValueError(f"Invalid framebuffer {name}")
    delta = max(abs(a-b) for a, b in zip(before, after))
    maximum = max(maximum, delta)
    if delta > 3:
        raise ValueError(f"{name} differs by {delta} gray levels")
print(f"16 frame pairs checked, maximum grayscale difference {maximum}/255")
