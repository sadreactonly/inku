"""Generate deterministic EPUB fixtures with original text and artwork."""

import base64
from pathlib import Path
import struct
import sys
import zlib
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo


CONTAINER = """<container version="1.0"
 xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
 <rootfiles><rootfile full-path="book.opf"
  media-type="application/oebps-package+xml"/></rootfiles>
</container>"""

# A baseline grayscale JPEG of the same 24 × 16 four-patch chart as the
# PNG below, with white in place of its transparent corner. The fixture
# generator needs only the Python standard library.
JPEG = base64.b64decode(
    "/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAEBAQEBAQEBAQEBAQECAgMCAgICAgQDAwID"
    "BQQFBQUEBAQFBgcGBQUHBgQEBgkGBwgICAgIBQYJCgkICgcICAj/wAALCAAQABgBAREA"
    "/8QAFQABAQAAAAAAAAAAAAAAAAAACgn/xAAcEAEAAAcBAAAAAAAAAAAAAAAACQpHSYWH"
    "xMb/2gAIAQEAAD8AfwAHPOWutkeaADMAWAhR16wncsA//9k="
)


def png_chunk(kind, data):
    return struct.pack(">I", len(data)) + kind + data + struct.pack(
        ">I", zlib.crc32(kind + data)
    )


def chart_png(width=24, height=16):
    header = struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)
    patches = ((0, 0), (0, 255), (96, 255), (192, 255))
    rows = []
    # The oversized case is a short malformed image with a valid large
    # header, so preflight can reject dimensions without allocating pixels.
    for y in range(min(height, 16)):
        row = bytearray([0])
        for x in range(min(width, 24)):
            gray, alpha = patches[(y >= 8) * 2 + (x >= 12)]
            row.extend((gray, gray, gray, alpha))
        rows.append(row)
    return (
        b"\x89PNG\r\n\x1a\n"
        + png_chunk(b"IHDR", header)
        + png_chunk(b"IDAT", zlib.compress(b"".join(rows), level=9))
        + png_chunk(b"IEND", b"")
    )


def chapter(title, body):
    return (
        '<html xmlns="http://www.w3.org/1999/xhtml">'
        f'<head><title>{title}</title></head><body>{body}</body></html>'
    )


def write_book(path, files):
    with ZipFile(path, "w") as book:
        book.writestr(ZipInfo("mimetype"), "application/epub+zip")
        book.writestr(ZipInfo("META-INF/container.xml"), CONTAINER, ZIP_DEFLATED)
        for name, contents in files.items():
            book.writestr(ZipInfo(name), contents, ZIP_DEFLATED)


def navigation(version, bare):
    if version == 3:
        return chapter(
            "Contents",
            '<nav xmlns:epub="http://www.idpf.org/2007/ops" epub:type="toc">'
            '<ol><li><a href="a.xhtml#north">North</a><ol>'
            '<li><a href="a.xhtml#inlet">Nested inlet</a></li>'
            '<li><span>Chart notes</span><ol><li><a href="a.xhtml#inlet">Inlet details</a></li></ol></li></ol></li>'
            '<li><a href="b.xhtml#harbour">Harbour</a></li></ol></nav>',
        )
    points = """
      <navPoint id="north" playOrder="1">
        <navLabel><text>North</text></navLabel><content src="a.xhtml#north"/>
        <navPoint id="inlet" playOrder="2">
          <navLabel><text>Nested inlet</text></navLabel>
          <content src="a.xhtml#inlet"/>
        </navPoint>
      </navPoint>
      <navPoint id="harbour" playOrder="3">
        <navLabel><text>Harbour</text></navLabel><content src="b.xhtml#harbour"/>
      </navPoint>"""
    return f"""<ncx version="2005-1" xmlns="http://www.daisy.org/z3986/2005/ncx/">
      <head><meta name="dtb:uid" content="urn:ink:atlas"/></head>
      <docTitle><text>Ink Atlas</text></docTitle>
      <navMap>{'' if bare else points}</navMap></ncx>"""


def feature_book(path, version, *, bare=False, cover_data=None, variant=None):
    cover, chart = ("cover.png", "chart.jpg") if version == 3 else ("cover.jpg", "chart.png")
    nav = "nav.xhtml" if version == 3 else "toc.ncx"
    nav_type = "application/xhtml+xml" if version == 3 else "application/x-dtbncx+xml"
    nav_property = 'properties="nav"' if version == 3 else ""
    cover_property = 'properties="cover-image"' if version == 3 else ""
    cover_meta = '<meta name="cover" content="cover"/>' if version == 2 and not bare else ""
    spine_toc = 'toc="toc"' if version == 2 else ""
    modified = '<meta property="dcterms:modified">2026-01-01T00:00:00Z</meta>' if version == 3 else ""
    assets = ""
    if not bare:
        cover_type = "image/png" if cover.endswith(".png") else "image/jpeg"
        chart_type = "image/png" if chart.endswith(".png") else "image/jpeg"
        assets = f"""
          <item id="c" href="c.xhtml" media-type="application/xhtml+xml"/>
          <item id="cover" href="{cover}" media-type="{cover_type}" {cover_property}/>
          <item id="chart" href="{chart}" media-type="{chart_type}"/>"""
    last = '<itemref idref="c"/>' if not bare else ""
    files = {
        "book.opf": f"""<package version="{version}.0" unique-identifier="uid"
          xmlns="http://www.idpf.org/2007/opf">
          <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
            <dc:title>Ink Atlas</dc:title><dc:creator>Ada Vale</dc:creator>
            <dc:creator>Luka Ilić</dc:creator><dc:language>en</dc:language>
            <dc:publisher>Ink Press</dc:publisher>
            <dc:identifier id="uid">urn:ink:atlas</dc:identifier>
            <dc:identifier>isbn:9780000000002</dc:identifier>
            {cover_meta}{modified}
          </metadata><manifest>
            <item id="toc" href="{nav}" media-type="{nav_type}" {nav_property}/>
            <item id="a" href="a.xhtml" media-type="application/xhtml+xml"/>
            <item id="b" href="b.xhtml" media-type="application/xhtml+xml"/>
            {assets}
          </manifest><spine {spine_toc}>
            <itemref idref="a"/><itemref idref="b"/>{last}
          </spine></package>""",
        nav: navigation(version, bare),
    }
    if bare:
        files["a.xhtml"] = chapter("First", "<p>No optional artwork or navigation.</p>")
        files["b.xhtml"] = chapter("Second", "<p>Plain passage.</p>")
    else:
        files["a.xhtml"] = chapter(
            "North",
            """
            <h1 id="north">North marker</h1>
            <p>Café 😀 e&#769; <span dir="rtl">שלום</span> fi</p>
            <p>One   space <em>split</em><strong>word</strong> soft&#173;hyphen.</p>
            <p><a href="b.xhtml#harbour">Read the harbour chart and follow the route beyond the headland</a></p>
            <p><a href="https://example.invalid/">External resource</a>
            <a href="b.xhtml#unknown">Broken destination</a></p>
            <h2 id="inlet">Nested inlet</h2><p>Echo echo echo.</p>
            """ + f'<p><img src="{chart}" width="144" height="96" alt=""/></p>',
        )
        text = " ".join(f"Passage{i:03d} through the inlet." for i in range(256))
        files["b.xhtml"] = chapter(
            "Harbour",
            f'<h1 id="harbour"><span style="display:none">Hidden</span>Harbour target</h1><p>{text}</p>'
            '<p><a href="a.xhtml#north">Return to North marker</a></p>',
        )
        files["c.xhtml"] = chapter(
            "Chart", f'<p><img src="{chart}" width="144" height="96" alt=""/></p>'
        )
        if cover_data is None:
            cover_data = chart_png() if version == 3 else JPEG
        files[cover] = cover_data
        files[chart] = JPEG if version == 3 else chart_png()
    if variant == "unsafe":
        files["../escape"] = "unsafe"
    if variant == "inline":
        uri = base64.b64encode(chart_png(65536, 65536)).decode()
        files["a.xhtml"] = chapter("Inline", f'<p>Safe<img src="data:image/png;base64,{uri}"/></p>')
    if variant == "dense":
        files["a.xhtml"] = chapter("Dense", "<p>" + "word " * 15000 + "</p>")
    if variant == "breaks":
        rows = "<br/>".join(f"Row{i:03d}" for i in range(32))
        paragraphs = "".join(f"<p>Row{i:03d}</p>" for i in range(32, 64))
        files["a.xhtml"] = chapter("Breaks", f"<p>{rows}</p>{paragraphs}")
    write_book(path, files)


if __name__ == "__main__":
    output = Path(sys.argv[1])
    feature_book(output / "features-v2.epub", 2)
    feature_book(output / "features-v3.epub", 3)
    feature_book(output / "bare.epub", 2, bare=True)
    feature_book(output / "oversized.epub", 3, cover_data=chart_png(65536, 65536))
    feature_book(output / "damaged-cover.epub", 3, cover_data=chart_png()[:33])
    (output / "malformed.epub").write_bytes(b"PK truncated fixture\n")
    for variant in ("unsafe", "inline", "dense", "breaks"):
        feature_book(output / f"{variant}.epub", 2, bare=True, variant=variant)
    feature_book(output / "unknown.epub", 3, cover_data=b"unknown format" * 40)
    feature_book(output / "broken-idat.epub", 3, cover_data=chart_png()[:-20])
