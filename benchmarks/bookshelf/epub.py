"""Extract only cover thumbnails and short display labels from local EPUBs."""
from pathlib import Path
import posixpath
import subprocess
import sys
import unicodedata
from urllib.parse import unquote
import xml.etree.ElementTree as ET
from zipfile import ZipFile


def read(z, name, limit):
    if z.getinfo(name).file_size > limit:
        raise ValueError("oversize EPUB resource")
    return z.read(name)


def label(text, limit):
    # The KOReader comparison's minimal glyph loop supports Latin-1.
    text = " ".join(unicodedata.normalize("NFKD", text).encode(
        "ascii", "ignore").decode().split())
    if not text:
        raise ValueError("missing display label")
    return text if len(text) <= limit else text[:limit-1] + "."


def extract(path):
    with ZipFile(path) as z:
        root = ET.fromstring(read(z, "META-INF/container.xml", 65536))
        opf = root.find(".//{*}rootfile").attrib["full-path"]
        doc = ET.fromstring(read(z, opf, 4194304))
        ref = doc.find(".//{*}meta[@name='cover']")
        items = doc.findall(".//{*}manifest/{*}item")
        cover = next(item for item in items if
                     "cover-image" in item.get("properties", "").split() or
                     (ref is not None and ref.get("content") in (item.get("id"), item.get("href"))))
        name = posixpath.normpath(posixpath.join(posixpath.dirname(opf),
                                                 unquote(cover.attrib["href"])))
        data = read(z, name, 16777216)
        fmt = "jpeg" if data.startswith(b"\xff\xd8") else "png"
        pixels = subprocess.check_output([
            "magick", "-limit", "area", "32MP", fmt + ":-", "-auto-orient",
            "-thumbnail", "144x192", "-background", "white", "-alpha", "remove",
            "-gravity", "center", "-extent", "144x192", "-colorspace", "Gray",
            "-depth", "8", "gray:-"], input=data, timeout=15)
        if len(pixels) != 144*192 or len(set(pixels)) < 2:
            raise ValueError("invalid cover")
        title = label(doc.findtext(".//{*}title"), 11)
        author = label(doc.findtext(".//{*}creator"), 17)
        return f"{title}\t{author}\n", pixels


if __name__ == "__main__":
    root, out = map(Path, sys.argv[1:])
    books = [extract(p) for p in sorted(root.rglob("*.epub"))[:64]]
    if not books:
        raise ValueError("no EPUBs")
    (out / "books.tsv").write_text("".join(b[0] for b in books))
    (out / "covers.y8").write_bytes(b"".join(b[1] for b in books))
    print(len(books), "EPUBs,", len({b[1] for b in books}), "distinct covers")
