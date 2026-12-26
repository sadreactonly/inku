"""Generate an original, deterministic EPUB for both native and Dart tests."""
import sys
from zipfile import ZipFile, ZipInfo, ZIP_DEFLATED

with ZipFile(sys.argv[1], 'w') as book:
    def add(path, text):
        info = ZipInfo(path)
        if path != 'mimetype':
            info.compress_type = ZIP_DEFLATED
        book.writestr(info, text.encode())

    add('mimetype', 'application/epub+zip')
    add('META-INF/container.xml', '''<container version="1.0"
      xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
      <rootfiles><rootfile full-path="book.opf"
      media-type="application/oebps-package+xml"/></rootfiles></container>''')
    add('book.opf', '''<package version="2.0" unique-identifier="uid"
      xmlns="http://www.idpf.org/2007/opf">
      <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
      <dc:title>Field Journal</dc:title><dc:creator>Ink Studio</dc:creator>
      <dc:language>en</dc:language><dc:identifier id="uid">ink-journal</dc:identifier>
      </metadata><manifest>
      <item id="toc" href="toc.ncx" media-type="application/x-dtbncx+xml"/>
      <item id="a" href="a.xhtml" media-type="application/xhtml+xml"/>
      <item id="b" href="b.xhtml" media-type="application/xhtml+xml"/>
      </manifest><spine toc="toc"><itemref idref="a"/><itemref idref="b"/></spine></package>''')
    points = ''
    for chapter, title in [('a', 'Mountain'), ('b', 'Harbour' if len(sys.argv) == 2 else 'Valley')]:
        order = 1 if chapter == 'a' else 2
        points += f'''<navPoint id="{chapter}" playOrder="{order}">
          <navLabel><text>{title}</text></navLabel>
          <content src="{chapter}.xhtml"/></navPoint>'''
        paragraphs = ''.join(
            f'<p>{title}{i:03d} At dawn Zoë counted {i} swifts above the café. '
            f'The wind shifted as she sketched the skyline in blue ink. '
            f'Note{chapter}{i:03d}.</p>' for i in range(100))
        add(chapter + '.xhtml', f'''<html xmlns="http://www.w3.org/1999/xhtml">
          <head><title>{title}</title></head><body><h1>{title}</h1>
          {paragraphs}</body></html>''')
    add('toc.ncx', f'''<ncx version="2005-1" xmlns="http://www.daisy.org/z3986/2005/ncx/">
      <head><meta name="dtb:uid" content="ink-journal"/></head>
      <docTitle><text>Field Journal</text></docTitle><navMap>{points}</navMap></ncx>''')
