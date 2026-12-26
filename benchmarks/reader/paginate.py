"""Prepare identical pages from Project Gutenberg ebook 11, Lewis Carroll."""
import json
import re
import subprocess
from pathlib import Path

ratio, *advances = map(float, subprocess.check_output(["./metrics"]).split())
text = Path("alice.txt").read_text(encoding="utf-8-sig").split("*** END OF")[0]
text = text.translate(str.maketrans({"“":'"',"”":'"',"‘":"'","’":"'","—":" -- ","_":"","…":"..."}))
chapters = re.split(r"^CHAPTER [IVX]+\.\s*\n", text, flags=re.M)[1:]
assert len(chapters) == 12
book = []
for size, rows in [(42,17),(50,14)]:
    pages = []
    for number, chapter in enumerate(chapters,1):
        lines = []
        for paragraph in re.split(r"\n\s*\n", chapter.replace("*", " ")):
            line, width = [], 0
            for word in paragraph.split():
                assert all(32 <= ord(c) < 256 for c in word), word
                advance = sum(advances[ord(c)-32] for c in word)*size
                if advance + width > 1100:
                    assert line and advance <= 1100, word
                    lines.append(" ".join(line))
                    line, width = [], 0
                line.append(word)
                width += advance + advances[0]*size
            if line:
                lines.append(" ".join(line))
        offset = 0
        for i in range(0,len(lines),rows):
            block = lines[i:i+rows]
            pages.append([number, offset, block])
            offset += sum(len(s.split()) for s in block)
    print(size, len(pages), "pages")
    book.append(pages)
Path("book.json").write_text(json.dumps([ratio,book],separators=(",",":")))
