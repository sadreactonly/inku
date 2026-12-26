"""Generate our test book without depending on a PDF library."""
from pathlib import Path

root = Path(__file__).resolve().parents[3] / "build/ink_mupdf"
root.mkdir(parents=True, exist_ok=True)


def stream(commands):
    return f"<< /Length {len(commands)} >>\nstream\n{commands}\nendstream"


# Page 1 maps (x,y) to (x,300-y). Page 2 maps to (y-40,x-30).
# Interior samples in display order TL, TR, BL, BR are 0, .5, .75, .25.
objects = [
    "<< /Type /Catalog /Pages 2 0 R >>",
    "<< /Type /Pages /Count 2 /Kids [3 0 R 4 0 R] "
    "/Resources << /Font << /F1 5 0 R >> >> >> >>",
    "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 200 300] /Contents 6 0 R >>",
    "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 250 400] "
    "/CropBox [30 40 190 360] /Rotate 90 /Contents 7 0 R >>",
    "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>",
    stream("""0 g 0 260 40 40 re f
.5 g 160 260 40 40 re f
.75 g 0 0 40 40 re f
.25 g 160 0 40 40 re f
0 g BT /F1 24 Tf 28 165 Td (Ink PDF) Tj ET
BT /F1 12 Tf 28 138 Td (Portrait / page one) Tj ET"""),
    stream("""0 g 30 40 40 40 re f
.5 g 30 320 40 40 re f
.75 g 150 40 40 40 re f
.25 g 150 320 40 40 re f
0 g BT /F1 22 Tf 0 1 -1 0 105 96 Tm (Rotated and cropped) Tj ET
BT /F1 12 Tf 0 1 -1 0 130 96 Tm (Landscape / page two) Tj ET"""),
]
data = bytearray(b"%PDF-1.4\n")
offsets = []
for index, obj in enumerate(objects, 1):
    offsets.append(len(data))
    data.extend(f"{index} 0 obj\n{obj}\nendobj\n".encode("ascii"))
xref = len(data)
size = len(objects) + 1
data.extend(f"xref\n0 {size}\n0000000000 65535 f \n".encode())
for offset in offsets:
    data.extend(f"{offset:010} 00000 n \n".encode())
data.extend(f"trailer\n<< /Size {size} /Root 1 0 R >>\nstartxref\n{xref}\n%%EOF\n".encode())
(root / "Ink sample.pdf").write_bytes(data)
(root / "invalid.pdf").write_bytes(b"%PDF-1.7\ninvalid")
(root / "other.txt").write_bytes(b"Plain text")
# Replace a graphics operator without changing stream lengths or xref offsets.
(root / "damaged.pdf").write_bytes(data.replace(b"re f", b"BAD!", 1))
