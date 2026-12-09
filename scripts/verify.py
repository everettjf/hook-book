#!/usr/bin/env python3
from html.parser import HTMLParser
from pathlib import Path
from urllib.parse import unquote, urlsplit
import posixpath
import re
import zipfile
import xml.etree.ElementTree as ET

OUT = Path(__file__).resolve().parents[1] / "dist"


class HTMLLinks(HTMLParser):
    def __init__(self, text):
        super().__init__()
        self.ids = set()
        self.references = []
        self.feed(text)

    def handle_starttag(self, tag, attributes):
        attrs = dict(attributes)
        if "id" in attrs:
            if attrs["id"] in self.ids:
                raise ValueError(f"Duplicate HTML ID {attrs['id']}")
            self.ids.add(attrs["id"])
        self.references.extend(attrs[attr] for attr in ("href", "src", "action") if attr in attrs)


def check_links(entries, available):
    for name, (ids, references) in entries.items():
        for ref in references:
            uri = urlsplit(ref)
            if uri.scheme or uri.netloc:
                continue
            path = unquote(uri.path)
            target = posixpath.normpath(posixpath.join(posixpath.dirname(name), path)) if path else name
            if target not in available:
                raise ValueError(f"{name}: missing target {ref}")
            anchor = unquote(uri.fragment)
            if anchor and (target not in entries or anchor not in entries[target][0]):
                raise ValueError(f"{name}: missing anchor {ref}")


def verify_site():
    files = {path.name for path in OUT.iterdir() if path.is_file()}
    documents = {}
    for path in sorted(OUT.glob("*.html")):
        page = HTMLLinks(path.read_text())
        documents[path.name] = (page.ids, page.references)
    check_links(documents, files)
    print(f"Checked internal links and anchors in {len(documents)} HTML documents.")


def verify_epub():
    with zipfile.ZipFile(OUT / "the-hook-book.epub") as book:
        assert book.namelist()[0] == "mimetype"
        assert book.read("mimetype") == b"application/epub+zip"
        assert book.getinfo("mimetype").compress_type == zipfile.ZIP_STORED
        assert book.testzip() is None
        documents = {}
        for name in book.namelist():
            if name.endswith((".xml", ".xhtml", ".opf", ".ncx")):
                root = ET.fromstring(book.read(name))
                if name.endswith(".xhtml"):
                    ids = [element.attrib["id"] for element in root.iter() if "id" in element.attrib]
                    assert len(ids) == len(set(ids)), name
                    links = [value for element in root.iter() for attr, value in element.attrib.items()
                             if attr in {"href", "src"}]
                    documents[name] = (set(ids), links)
        check_links(documents, set(book.namelist()))
        print(f"Checked EPUB package, XML and links in {len(documents)} XHTML documents.")


def verify_pdf():
    contents = (OUT / "the-hook-book.pdf").read_bytes()
    assert contents.startswith(b"%PDF-")
    pages = len(re.findall(rb"/Type\s*/Page\b", contents))
    assert pages >= 15, pages
    print(f"Checked PDF signature and {pages} page objects.")


if __name__ == "__main__":
    verify_site()
    verify_epub()
    verify_pdf()
