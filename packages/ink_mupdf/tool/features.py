"""Write deterministic, original PDF feature fixtures in build/ink_mupdf."""

from pathlib import Path
from struct import iter_unpack, unpack_from
from zlib import compress

ROOT = Path(__file__).resolve().parents[3]
OUT = ROOT / "build/ink_mupdf"
FONT = ROOT / "packages/ink_ui/native/assets/Roboto-Regular.ttf"


def ascii_bytes(value):
    return value.encode("ascii") if isinstance(value, str) else value


def unicode_string(value):
    return "<FEFF" + value.encode("utf-16-be").hex().upper() + ">"


def pdf_ref(obj):
    return f"{obj} 0 R"


class Pdf:
    def __init__(self):
        self.objects = []

    def add(self, obj=b""):
        self.objects.append(ascii_bytes(obj))
        return len(self.objects)

    def set(self, index, obj):
        self.objects[index - 1] = ascii_bytes(obj)

    def stream(self, contents, entries="", *, zipped=False):
        contents = ascii_bytes(contents)
        if zipped:
            contents = compress(contents, level=9)
            entries += " /Filter /FlateDecode"
        return self.add(
            f"<< /Length {len(contents)} {entries} >>\nstream\n".encode()
            + contents + b"\nendstream"
        )

    def write(self, name, catalog, info=None, *, extra=""):
        data = bytearray(b"%PDF-1.7\n%\xe2\xe3\xcf\xd3\n")
        offsets = []
        for index, obj in enumerate(self.objects, 1):
            offsets.append(len(data))
            data.extend(f"{index} 0 obj\n".encode())
            data.extend(obj + b"\nendobj\n")
        xref = len(data)
        size = len(self.objects) + 1
        data.extend(f"xref\n0 {size}\n0000000000 65535 f \n".encode())
        for offset in offsets:
            data.extend(f"{offset:010} 00000 n \n".encode())
        info_entry = f" /Info {pdf_ref(info)}" if info else ""
        data.extend(
            f"trailer\n<< /Size {size} /Root {pdf_ref(catalog)}{info_entry}{extra} >>\n"
            f"startxref\n{xref}\n%%EOF\n".encode()
        )
        (OUT / name).write_bytes(data)


def cmap(pdf, mappings, digits):
    codes = sorted(mappings)
    limit = "FF" * (digits // 2)
    parts = [
        "/CIDInit /ProcSet findresource begin\n12 dict begin\nbegincmap",
        "/CIDSystemInfo << /Registry (Adobe) /Ordering (UCS) /Supplement 0 >> def",
        "/CMapName /InkFixtureUnicode def\n/CMapType 2 def",
        f"1 begincodespacerange\n<{'0' * digits}> <{limit}>\nendcodespacerange",
    ]
    for start in range(0, len(codes), 100):
        batch = codes[start:start + 100]
        parts.append(f"{len(batch)} beginbfchar")
        for code in batch:
            uni = mappings[code].encode("utf-16-be").hex().upper()
            parts.append(f"<{code:0{digits}X}> <{uni}>")
        parts.append("endbfchar")
    parts.append("endcmap\nCMapName currentdict /CMap defineresource pop\nend\nend")
    return pdf.stream("\n".join(parts))


def u16(data, offset):
    return unpack_from(">H", data, offset)[0]


def ttf_glyphs(cmap_table):
    # Use Roboto's Windows BMP cmap (format 4).
    count = u16(cmap_table, 2)
    records = cmap_table[4:4 + count * 8]
    offset = next(o for platform, encoding, o in iter_unpack(">HHI", records)
                  if platform == 3 and encoding == 1)
    assert u16(cmap_table, offset) == 4
    count = u16(cmap_table, offset + 6) // 2
    ends = offset + 14
    starts = ends + count * 2 + 2
    deltas = starts + count * 2
    ranges = deltas + count * 2
    glyphs = {}
    for index in range(count):
        cell = index * 2
        start = u16(cmap_table, starts + cell)
        end = u16(cmap_table, ends + cell)
        delta = u16(cmap_table, deltas + cell)
        glyph_range = u16(cmap_table, ranges + cell)
        for code in range(start, end + 1):
            glyph = u16(cmap_table, ranges + cell + glyph_range + 2 * (code - start)) \
                if glyph_range else code
            if glyph or not glyph_range:
                glyphs[code] = (glyph + delta) % 65536
    return glyphs


def roboto(pdf, *, spacing_marks=False):
    # Embed the repository font as CIDFontType2 with explicit glyph and
    # Unicode mappings. Roboto_LICENSE.txt beside the source font applies.
    font = FONT.read_bytes()
    directory = font[12:12 + 16 * u16(font, 4)]
    tables = {tag: font[offset:offset + size]
              for tag, _, offset, size in iter_unpack(">4sIII", directory)}
    glyphs = ttf_glyphs(tables[b"cmap"])
    units = u16(tables[b"head"], 18)
    metric_count = u16(tables[b"hhea"], 34)
    metrics = tables[b"hmtx"]
    used = list(range(32, 127)) + [0x0301, 0xFB01]
    widths = []
    for code in used:
        index = min(glyphs[code], metric_count - 1)
        width = u16(metrics, index * 4)
        widths.append(f"{code} [{width * 1000 / units:.5f}]")
    cid_to_gid = bytearray(2 * (max(used) + 1))
    for code in used:
        cid_to_gid[2 * code:2 * code + 2] = glyphs[code].to_bytes(2, "big")
    glyph_map = pdf.stream(bytes(cid_to_gid), zipped=True)
    embedded = pdf.stream(font, f"/Length1 {len(font)}", zipped=True)
    descriptor = pdf.add(
        "<< /Type /FontDescriptor /FontName /Roboto-Regular /Flags 4 "
        "/FontBBox [-740 -271 1148 1057] /ItalicAngle 0 /Ascent 928 "
        f"/Descent -244 /CapHeight 710 /StemV 80 /FontFile2 {pdf_ref(embedded)} >>"
    )
    descendant = pdf.add(
        "<< /Type /Font /Subtype /CIDFontType2 /BaseFont /Roboto-Regular "
        "/CIDSystemInfo << /Registry (Adobe) /Ordering (Identity) /Supplement 0 >> "
        f"/FontDescriptor {pdf_ref(descriptor)} /CIDToGIDMap {pdf_ref(glyph_map)} "
        f"/W [{' '.join(widths)}] >>"
    )
    mapping = {code: chr(code) for code in used}
    mapping[0xFB01] = "fi"
    if spacing_marks:
        # Reuse the colon's two-dot contour as a spacing combining visarga.
        # Each cluster has several visible quads while text stays below its
        # ceiling and the cluster count stays below the geometry ceiling.
        mapping[ord(":")] = "\u0903"
    unicode_map = cmap(pdf, mapping, 4)
    return pdf.add(
        "<< /Type /Font /Subtype /Type0 /BaseFont /Roboto-Regular "
        f"/Encoding /Identity-H /DescendantFonts [{pdf_ref(descendant)}] "
        f"/ToUnicode {pdf_ref(unicode_map)} >>"
    )


def symbols(pdf):
    # Self-authored vector glyphs for a small Hebrew run and an open book.
    definitions = [
        ("alef", "א", "80 100 m 505 605 l 400 650 l 60 220 l f\n"
                       "65 630 m 540 100 l 575 180 l 140 690 l f"),
        ("bet", "ב", "75 650 m 455 650 l 515 555 l 515 190 l 570 190 l "
                      "570 100 l 55 100 l 55 190 l 405 190 l 405 550 l 75 550 l f"),
        ("gimel", "ג", "160 650 m 345 650 l 410 560 l 410 295 l 535 100 l "
                        "405 100 l 338 226 l 230 100 l 65 100 l 300 350 l 300 540 l 160 540 l f"),
        ("book", "📖", "30 635 m 145 695 l 280 640 l 415 695 l 560 635 l "
                       "560 165 l 415 220 l 280 165 l 145 220 l 30 165 l h "
                       "95 590 m 95 255 l 145 280 l 250 237 l 250 580 l 145 631 l h "
                       "310 580 m 310 237 l 415 280 l 495 255 l 495 590 l 415 631 l h f*"),
    ]
    glyphs = []
    mappings = {}
    for code, (name, character, drawing) in enumerate(definitions, 1):
        glyph = pdf.stream(f"600 0 0 0 600 700 d1\n0 g\n{drawing}")
        glyphs.append(f"/{name} {pdf_ref(glyph)}")
        mappings[code] = character
    unicode_map = cmap(pdf, mappings, 2)
    names = " ".join(f"/{name}" for name, _, _ in definitions)
    return pdf.add(
        "<< /Type /Font /Subtype /Type3 /Name /Symbols /FontBBox [0 0 600 700] "
        "/FontMatrix [0.001 0 0 0.001 0 0] /FirstChar 1 /LastChar 4 "
        "/Widths [600 600 600 600] /Resources << >> "
        f"/CharProcs << {' '.join(glyphs)} >> "
        f"/Encoding << /Differences [1 {names}] >> /ToUnicode {pdf_ref(unicode_map)} >>"
    )


def draw_text(text, x, y, size=14, matrix="1 0 0 1"):
    encoded = text.encode("utf-16-be").hex()
    return f"BT /F1 {size} Tf {matrix} {x} {y} Tm <{encoded}> Tj ET\n"


def image(pdf, width, height, samples, attributes="", *, zipped=False):
    return pdf.stream(
        samples, f"/Type /XObject /Subtype /Image /ColorSpace /DeviceGray "
        f"/BitsPerComponent 8 /Width {width} /Height {height} {attributes}", zipped=zipped
    )


def make_page(pdf, pages, page, content, *, media="0 0 260 370", options=""):
    stream = pdf.stream(content, zipped=True)
    pdf.set(
        page, f"<< /Type /Page /Parent {pdf_ref(pages)} /MediaBox [{media}] "
        f"/Contents {pdf_ref(stream)} {options} >>"
    )


def make_tree(pdf, tree, pages, fonts, *, options=""):
    refs = " ".join(map(pdf_ref, pages))
    pdf.set(
        tree, f"<< /Type /Pages /Count {len(pages)} /Kids [{refs}] "
        f"/Resources << /Font << {fonts} >> {options} >> >>"
    )


XMP = """<?xml version="1.0" encoding="UTF-8"?>
<x:xmpmeta xmlns:x="adobe:ns:meta/">
 <rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">
  <rdf:Description rdf:about="" xmlns:dc="http://purl.org/dc/elements/1.1/"
                   xmlns:xmp="http://ns.adobe.com/xap/1.0/">
   <dc:title><rdf:Alt><rdf:li xml:lang="x-default">XMP 文</rdf:li></rdf:Alt></dc:title>
   <dc:creator><rdf:Seq><rdf:li>Žana</rdf:li><rdf:li>李明</rdf:li></rdf:Seq></dc:creator>
   <dc:contributor><rdf:Bag><rdf:li>Αλέξης</rdf:li></rdf:Bag></dc:contributor>
   <dc:language><rdf:Bag><rdf:li>fr-FR</rdf:li></rdf:Bag></dc:language>
   <dc:publisher><rdf:Bag><rdf:li>Čitač Press</rdf:li></rdf:Bag></dc:publisher>
   <dc:identifier>urn:ink:one</dc:identifier>
   <xmp:Identifier><rdf:Bag><rdf:li>isbn:9780000000002</rdf:li></rdf:Bag></xmp:Identifier>
  </rdf:Description>
 </rdf:RDF>
</x:xmpmeta>
"""


def features(name, *, use_info=True):
    pdf = Pdf()
    catalog, tree = pdf.add(), pdf.add()
    pages = [pdf.add() for _ in range(6)]
    font, special = roboto(pdf), symbols(pdf)
    # The last quadrant is covered by a soft mask. Compositing over white
    # yields 255 there, and the top-right and bottom-left are 96 and 160.
    mask = image(pdf, 8, 4, bytes(([255] * 8) * 2 + ([255] * 4 + [0] * 4) * 2))
    thumb = image(pdf, 8, 4, bytes(([0] * 4 + [96] * 4) * 2 + ([160] * 4 + [32] * 4) * 2),
                  f"/SMask {pdf_ref(mask)}")
    scan = image(pdf, 4, 3, bytes([0, 0, 128, 128, 0, 128, 255, 255, 128, 255, 255, 255]))
    fonts = f"/F1 {pdf_ref(font)} /FS {pdf_ref(special)}"
    make_tree(pdf, tree, pages, fonts, options=f"/XObject << /Scan {pdf_ref(scan)} >>")

    named_destination = f"[{pdf_ref(pages[1])} /XYZ 150.6875 120.375 null]"
    names = pdf.add(f"<< /Names [(rotated) {named_destination}] >>")
    other_destination = f"[{pdf_ref(pages[2])} /XYZ 75.25 112.75 null]"
    outlines, heading, child, sibling, appendix = (pdf.add() for _ in range(5))
    pdf.set(outlines, f"<< /Type /Outlines /First {pdf_ref(heading)} /Last {pdf_ref(appendix)} /Count 4 >>")
    pdf.set(heading, f"<< /Title (Chapters) /Parent {pdf_ref(outlines)} /Next {pdf_ref(appendix)} "
            f"/First {pdf_ref(child)} /Last {pdf_ref(sibling)} /Count 2 >>")
    pdf.set(child, f"<< /Title (Rotated chapter) /Parent {pdf_ref(heading)} "
            f"/Next {pdf_ref(sibling)} /Dest (rotated) >>")
    pdf.set(sibling, f"<< /Title (Other chapter) /Parent {pdf_ref(heading)} "
            f"/Prev {pdf_ref(child)} /Dest {other_destination} >>")
    pdf.set(appendix, f"<< /Title (Appendix) /Parent {pdf_ref(outlines)} "
            f"/Prev {pdf_ref(heading)} /Dest [{pdf_ref(pages[5])} /Fit] >>")

    def link(rect, action, *, options=""):
        return pdf.add(f"<< /Type /Annot /Subtype /Link /Rect [{rect}] "
                       f"/Border [0 0 0] {action} {options} >>")

    first = link("5.5 280 60 308", "/A << /S /GoTo /D (rotated) >>")
    overlap = link("30 280 80 298", f"/Dest {other_destination}")
    multibox = link(
        "90 265 172 295", f"/Dest [{pdf_ref(pages[3])} /Fit]",
        options="/QuadPoints [90 280 120 280 120 295 90 295 140 265 172 265 172 277 140 277]",
    )
    outside = link("0 0 5 9", "/Dest (rotated)")
    broken = link("90 240 155 252", "/Dest (unknown)")
    external = link("90 222 155 233", "/A << /S /URI /URI (https://example.invalid/) >>")
    remote = link("90 202 155 213", "/A << /S /GoToR /F (external.pdf) /D [0 /Fit] >>")
    launch = link("90 182 155 193", "/A << /S /Launch /F (external) >>")
    script = link("90 162 155 173", "/A << /S /JavaScript /JS (void 0) >>")
    bad_rect = link("10 20 30", "/Dest (rotated)")
    bad_quad = link("90 162 155 173", "/Dest (rotated)",
                    options="/QuadPoints [90 162 155 /Bad 155 173 90 173]")
    links = " ".join(map(pdf_ref, [bad_rect, first, overlap, bad_quad, multibox,
                                     outside, broken, external, remote, launch, script]))

    # p0 display is (x - 10.25, 340.75 - y).
    # Draw a corner patch across two boundaries, an outside patch, and
    # the three other corners with distinct values in reading order.
    p0 = (
        "0 g 2 319 29 30 re f\n.5 g 210 319 39 30 re f\n"
        ".75 g 2 8 29 32 re f\n.25 g 210 8 39 32 re f\n"
        "0 g 1 100 5 24 re f\n"
        "BT /F1 14 Tf 1 0 0 1 35 253 Tm <0049006e006b0020> Tj "
        "<0069006e006b0020> Tj <0049006e006b> Tj ET\n"
        + draw_text("across", 35, 221)
    )
    make_page(pdf, tree, pages[0], p0, options=f"/CropBox [10.25 20.5 230.75 340.75] "
              f"/Thumb {pdf_ref(thumb)} /Annots [{links}]")

    # p1 display is (1.5 * (y - 40.25), 1.5 * (x - 30.5)).
    target_page = pdf_ref(pages[1])
    fit_links = [
        link("70 85 82 104", f"/Dest [{target_page} /FitH 120.375]"),
        link("70 110 82 129", f"/Dest [{target_page} /FitV 150.6875]"),
        link("70 135 82 154", f"/Dest [{target_page} /FitR 70.5625 120.375 130.65625 240.5625]"),
        link("70 160 82 179", f"/Dest [{target_page} /XYZ null 120.375 null]"),
        link("70 185 82 204", f"/Dest [{target_page} /Fit]"),
    ]
    p1 = (
        "0 g 24 31 24 28 re f\n.5 g 24 341 24 28 re f\n"
        ".75 g 174 31 24 28 re f\n.25 g 174 341 24 28 re f\n"
        "0 g 145 114 12 12 re f\n"
        + draw_text("pages", 87, 70, matrix="0 1 -1 0")
        + draw_text("Turn here", 113, 70, matrix="0 1 -1 0")
    )
    make_page(pdf, tree, pages[1], p1, media="0 0 240 420",
              options="/CropBox [30.5 40.25 190.75 360.75] /Rotate 90 /UserUnit 1.5 "
              f"/Annots [{' '.join(map(pdf_ref, fit_links))}]")

    # p2 display is (330.5 - x, y - 15.25). Content order is left column,
    # right column, then a line with accents, ligature and interleaved scripts.
    p2 = (
        "0 g 311 4 31 34 re f\n.5 g 17 4 31 34 re f\n"
        ".75 g 311 179 31 29 re f\n.25 g 17 179 31 29 re f\n"
        + draw_text("Left top", 298, 55, matrix="-1 0 0 -1")
        + draw_text("Left bottom", 298, 74, matrix="-1 0 0 -1")
        + draw_text("Right top", 171, 55, matrix="-1 0 0 -1")
        + draw_text("Right bottom", 171, 74, matrix="-1 0 0 -1")
        + "BT /F1 14 Tf -1 0 0 -1 298 121 Tm "
          "<0043006100660065030100200020fb010020> Tj "
          "/FS 14 Tf <04> Tj /F1 14 Tf <0020004c> Tj "
          "/FS 14 Tf <030201> Tj /F1 14 Tf <0052> Tj ET\n"
    )
    make_page(pdf, tree, pages[2], p2, media="0 0 350 220", options="/CropBox [19 15.25 330.5 196.75] /Rotate 180")

    # p3 display is (276.25 - y, 154.5 - x). Text starts before the
    # visible left edge on the first line, and is outside on the last.
    p3 = (
        "0 g 137 257 29 31 re f\n.5 g 137 17 29 31 re f\n"
        ".75 g 4 257 30 31 re f\n.25 g 4 17 30 31 re f\n"
        + draw_text("EDGE", 95, 279.75, size=20, matrix="0 -1 1 0")
        + draw_text("inside", 70, 239, matrix="0 -1 1 0")
        + draw_text("outside", 159, 239, matrix="0 -1 1 0")
    )
    make_page(pdf, tree, pages[3], p3, options="/CropBox [12.25 24.5 154.5 276.25] /Rotate 270")
    make_page(pdf, tree, pages[4], "")
    make_page(pdf, tree, pages[5], "q 80 0 0 60 50 95 cm /Scan Do Q\n")

    metadata = pdf.stream(XMP.encode(), "/Type /Metadata /Subtype /XML")
    title = unicode_string("Titre Ω")
    author = unicode_string("Zoë & 李")
    info = pdf.add(f"<< /Title {title} /Author {author} >>") if use_info else None
    catalog_language = f" /Lang {unicode_string('sr-Latn')}" if use_info else ""
    pdf.set(
        catalog,
        f"<< /Type /Catalog /Pages {pdf_ref(tree)} /Names << /Dests {pdf_ref(names)} >> "
        f"/Metadata {pdf_ref(metadata)} /Outlines {pdf_ref(outlines)}{catalog_language} >>"
    )
    pdf.write(name, catalog, info)


def limited_fixture(name, first_content="", *, thumb="", metadata=None, annotations=None,
                    outline=None, second_content=None, info_author=None,
                    media="0 0 260 370", spacing_marks=False):
    """Compose a small optional-resource fixture around a valid second page."""
    pdf = Pdf()
    catalog, tree = pdf.add(), pdf.add()
    first, second = pdf.add(), pdf.add()
    font = roboto(pdf, spacing_marks=spacing_marks)
    make_tree(pdf, tree, [first, second], f"/F1 {pdf_ref(font)}")
    first_options = ""
    if thumb == "damaged":
        number = image(pdf, 8, 4, b"not flate", "/Filter /FlateDecode")
    elif thumb == "mask":
        mask = image(pdf, 100000, 100000, b"x")
        number = image(pdf, 1, 1, b"x", f"/SMask /None /Mask {pdf_ref(mask)}")
    elif thumb == "oversized":
        number = image(pdf, 100000, 100000, b"")
    elif thumb == "rotated":
        number = image(pdf, 3, 2, bytes([0, 32, 64, 128, 160, 192]))
        first_options += "/Rotate 90 /CropBox [10 20 240 350] "
    else:
        number = None
    if number is not None:
        first_options += f"/Thumb {pdf_ref(number)} "
    if annotations == "oversized":
        refs = []
        for index in range(257):
            x, y = 5 + 12 * (index % 20), 15 + 16 * (index // 20)
            refs.append(pdf_ref(pdf.add(
                f"<< /Type /Annot /Subtype /Link /Rect [{x} {y} {x + 10} {y + 10}] "
                f"/Dest [{pdf_ref(second)} /Fit] >>"
            )))
        first_options += f"/Annots [{' '.join(refs)}]"
    catalog_options = ""
    if metadata is not None:
        number = pdf.stream(metadata, "/Type /Metadata /Subtype /XML", zipped=True)
        catalog_options += f"/Metadata {pdf_ref(number)} "
    if outline is not None:
        root = pdf.add()
        catalog_options += f"/Outlines {pdf_ref(root)} "
        if outline == "cycle":
            node = pdf.add()
            pdf.set(root, f"<< /Type /Outlines /First {pdf_ref(node)} /Last {pdf_ref(node)} /Count 2 >>")
            pdf.set(node, f"<< /Title (Loop) /Parent {pdf_ref(root)} "
                    f"/Next {pdf_ref(node)} /Dest [{pdf_ref(second)} /Fit] >>")
        elif outline == "labels":
            node = pdf.add()
            pdf.set(root, f"<< /Type /Outlines /First {pdf_ref(node)} /Last {pdf_ref(node)} /Count 1 >>")
            pdf.set(node, f"<< /Title ({'L' * 1025}) /Parent {pdf_ref(root)} "
                    f"/Dest [{pdf_ref(second)} /Fit] >>")
        else:
            nodes = [pdf.add() for _ in range(34)]
            pdf.set(root, f"<< /Type /Outlines /First {pdf_ref(nodes[0])} "
                    f"/Last {pdf_ref(nodes[0])} /Count {len(nodes)} >>")
            for index, node in enumerate(nodes):
                parent = pdf_ref(nodes[index - 1] if index else root)
                child = pdf_ref(nodes[index + 1]) if index + 1 < len(nodes) else None
                children = f"/First {child} /Last {child} /Count {len(nodes) - index - 1}" if child else ""
                pdf.set(node, f"<< /Title (Depth {index}) /Parent {parent} {children} >>")
    make_page(pdf, tree, first, first_content, media=media, options=first_options)
    if second_content is None:
        make_page(pdf, tree, second, draw_text("Recovery page", 50, 270))
    else:
        make_page(pdf, tree, second, second_content, media=media)
        third = pdf.add()
        make_page(pdf, tree, third, draw_text("Recovery page", 50, 270))
        make_tree(pdf, tree, [first, second, third], f"/F1 {pdf_ref(font)}")
    pdf.set(catalog, f"<< /Type /Catalog /Pages {pdf_ref(tree)} {catalog_options} >>")
    info = pdf.add(f"<< /Author {unicode_string(info_author)} >>") if info_author else None
    pdf.write(name, catalog, info)


def permission_fixture():
    pdf = Pdf()
    catalog = pdf.add("<< /Type /Catalog /Pages 2 0 R >>")
    pdf.add("<< /Type /Pages /Count 1 /Kids [3 0 R] >>")
    pdf.add(
        "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 200 100] "
        "/Resources << /Font << /F1 4 0 R >> >> /Contents 5 0 R >>"
    )
    pdf.add("<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>")
    # Generated by the pinned MuPDF 1.28.7 PDF writer (RC4-128, permission
    # flags ~PDF_PERM_COPY, empty user password, owner "ink-fixture-owner").
    # The sole encrypted object is stream 5: a 10×10 black patch at (12,12)
    # and Helvetica text "No copy" at (25,60). Fix both halves of /ID so a
    # fresh generator run produces the same test input.
    pdf.stream(bytes.fromhex(
        "de80433a28ea89898fd96add9fec7b7d119f9b0a414c2c1e3e7389bc48a24b2a8"
        "dded9875552f4af0186d052977b0e4555e0ac371b557d403b2964"
    ))
    pdf.write(
        "copy-restricted.pdf", catalog,
        extra=" /ID [(ink-fixture-0001) (ink-fixture-0001)]"
        " /Encrypt << /Filter /Standard /R 3 /V 2 /Length 128 /P -20 /EncryptMetadata true"
        " /O <1CA7DB20135EA740BFF0EF6CEE9E4DEA39880F7C783BA0B227E7195CD156E677>"
        " /U <3EAA92A8C2E77C070F9BF240FFA9BD2C28BF4E5E4E758A4164004E56FFFA0108> >>",
    )


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    features("features.pdf")
    features("xmp-only.pdf", use_info=False)
    permission_fixture()
    limited_fixture("optional-missing.pdf", "", info_author="Unsplit / Author")
    limited_fixture("optional-missing-all.pdf")
    limited_fixture("optional-blank.pdf", info_author="   ")
    limited_fixture("optional-long.pdf", info_author="a" * 1025)
    limited_fixture("optional-mask.pdf", thumb="mask")
    limited_fixture("optional-damaged.pdf", thumb="damaged", metadata=b"<rdf:RDF><broken>")
    limited_fixture("thumbnail-rotated.pdf", thumb="rotated")
    limited_fixture("optional-oversized.pdf", thumb="oversized",
                    metadata=b"<xmpmeta><!--" + b"x" * (8 * 1024 * 1024) + b"--></xmpmeta>")
    # An XML parser must never fetch or resolve this entity, including locally.
    hostile = (
        '<!DOCTYPE meta [<!ENTITY external SYSTEM "file:///not-a-fixture">]>'
        '<meta xmlns:dc="http://purl.org/dc/elements/1.1/">'
        '<dc:title>&external;</dc:title></meta>'
    )
    limited_fixture("optional-hostile.pdf", metadata=hostile)
    limited_fixture("excess-links.pdf", annotations="oversized")
    limited_fixture("outline-cycle.pdf", outline="cycle")
    limited_fixture("outline-depth.pdf", outline="depth")
    limited_fixture("outline-label.pdf", outline="labels")
    limited_fixture("damaged-recovery.pdf", "failing_operator\n")
    limited_fixture(
        "excess-text.pdf",
        "".join(draw_text("A" * 260, 20, 3060 - index * 10, size=12) for index in range(260)),
        second_content="".join(draw_text("A" * 150, 20, 3060 - index * 10, size=12)
                               for index in range(120)),
        media="0 0 2300 3100",
    )
    limited_fixture(
        "excess-boxes.pdf",
        "".join(draw_text("A:::" * 60, 20, 3060 - index * 15, size=12)
                for index in range(140)),
        media="0 0 2300 3100", spacing_marks=True,
    )


if __name__ == "__main__":
    main()
