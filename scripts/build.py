#!/usr/bin/env python3
import copy
import datetime
from html import escape
import json
from pathlib import Path
import posixpath
import re
import shutil
import subprocess
from urllib.parse import unquote, urlsplit

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "dist"
BOOK = json.loads((ROOT / "catalog/book.json").read_text())
PAGES = BOOK["pages"]
FIELDS = {
    "platform": "Platform", "mechanism": "Mechanism", "architecture": "Architecture",
    "permission": "Permission", "version": "Version", "research": "Research status",
    "experiment": "Experiment status", "signal": "Detection signal",
}
SLUG = re.compile(r"[a-z0-9]+(?:-[a-z0-9]+)*\Z")
EVIDENCE = {
    "macos-objc-imp": "restored value=6",
    "ios-imported-binding": "LC_DYLD_INFO_ONLY",
    "android-art-method": "attachment denied for non-debuggable control",
}


def require(condition, message):
    if not condition:
        raise ValueError(message)


def pandoc(source, *args):
    return subprocess.run(["pandoc", *args], input=source, check=True,
                          text=True, encoding="utf-8", stdout=subprocess.PIPE).stdout


def filename(page):
    return page.rsplit("/", 1)[-1] + ".html"


def references():
    paragraphs = []
    for source in BOOK["sources"]:
        fields = [source["role"]]
        for key in ("revision", "published", "updated", "accessed"):
            if key in source:
                fields.append(f"{key.capitalize()} {source[key]}")
        url = source["url"]
        paragraphs.append(
            f'## {source["id"].upper()} {{#{source["id"]}}}\n\n'
            f'[{source["title"]}](<{url}>)\n\n' + " · ".join(fields) + "."
        )
    return "\n\n".join(paragraphs)


def atlas():
    entries = []
    for technique in BOOK["techniques"]:
        dimensions = "\n".join(f"- {label} — {technique[key]}" for key, label in FIELDS.items())
        entries.append(
            f'::: {{.technique-card data-technique="{technique["id"]}"}}\n'
            f'## [{technique["title"]}](techniques/{technique["id"]}.md)\n\n'
            f'{dimensions}\n\n'
            f'Aliases — {", ".join(technique["aliases"])}\n\n'
            f'Last source review — {technique["reviewed"]}\n\n:::'
        )
    return "\n\n".join(entries)


def walk(value):
    if isinstance(value, dict):
        if "t" in value:
            yield value
        for item in value.values():
            yield from walk(item)
    elif isinstance(value, list):
        for item in value:
            yield from walk(item)


def validate_catalog():
    require(PAGES[0] == "index" and len(set(map(filename, PAGES))) == len(PAGES),
            "Pages need an index and unique output names")
    actual = {str(path.relative_to(ROOT / "docs").with_suffix("")) for path in
              (ROOT / "docs").rglob("*.md")}
    require(set(PAGES) == actual, f"Catalog pages differ from docs: {set(PAGES) ^ actual}")
    sources = {source["id"] for source in BOOK["sources"]}
    require(len(sources) == len(BOOK["sources"]), "Duplicate source ID")
    for source in BOOK["sources"]:
        require(SLUG.fullmatch(source["id"]), f"Invalid source ID: {source}")
        require(urlsplit(source["url"]).scheme == "https", f"Invalid source URL: {source}")
        datetime.date.fromisoformat(source["accessed"])
        if source["role"].startswith("Implementation"):
            require(source.get("revision"), f"Unpinned source: {source}")
    techniques = BOOK["techniques"]
    ids = {technique["id"] for technique in techniques}
    require(len(ids) == len(techniques), "Duplicate technique ID")
    require({f"techniques/{key}" for key in ids} ==
            {page for page in PAGES if page.startswith("techniques/")}, "Technique metadata mismatch")
    for technique in techniques:
        require(all(technique[key] for key in FIELDS), f"Missing metadata: {technique}")
        require(technique["sources"] and set(technique["sources"]) <= sources,
                f"Unknown source: {technique}")
        datetime.date.fromisoformat(technique["reviewed"])


def read_page(page):
    markdown = (ROOT / "docs" / f"{page}.md").read_text()
    if page == "references":
        markdown = markdown.replace("<!-- references -->", references())
    if page == "atlas":
        markdown = markdown.replace("<!-- atlas -->", atlas())
    parsed = json.loads(pandoc(markdown, "-f", "markdown", "-t", "json"))
    for node in walk(parsed):
        if node["t"] == "CodeBlock" and "evidence" in node["c"][0][1]:
            key = dict(node["c"][0][2])["file"]
            evidence = (ROOT / "experiments" / key / "observed.txt").read_text()
            require(EVIDENCE[key] in evidence, f"Incomplete evidence: {key}")
            node["c"] = [["", ["text"], []], evidence.rstrip()]
    headings = [node["c"] for node in walk(parsed) if node["t"] == "Header"]
    require(sum(heading[0] == 1 for heading in headings) == 1, f"Expected one page title: {page}")
    ids = [heading[1][0] for heading in headings]
    require(len(ids) == len(set(ids)), f"Duplicate heading ID: {page}")
    return parsed, headings


def inlines(items):
    return "".join(node["c"] if node["t"] == "Str" else " "
                   for node in walk(items) if node["t"] in {"Str", "Space", "SoftBreak"})


def render_site(page, title, body, headings, titles):
    groups = [
        ("Read", PAGES[1:8]), ("Explore", PAGES[8:13]), ("Project", PAGES[13:]),
    ]
    sections = []
    for name, paths in groups:
        links = []
        for path in paths:
            current = ' aria-current="page"' if path == page else ''
            links.append(f'<a href="{filename(path)}"{current}>{escape(titles[path])}</a>')
        sections.append(f'<div class="nav-group"><p>{name}</p>{"".join(links)}</div>')
    on_page = "".join(f'<a href="#{escape(attr[0])}">{escape(inlines(items))}</a>'
                      for level, attr, items in headings if level == 2)
    if page in {"atlas", "references"}:
        on_page = ""
    page_index = PAGES.index(page) if page in PAGES else -1
    onward = ""
    if 0 < page_index < 7:
        next_page = PAGES[page_index + 1]
        onward = f'<p class="onward">Continue reading <a href="{filename(next_page)}">{escape(titles[next_page])}</a></p>'
    if page == "edition":
        body += ('<p class="downloads"><a href="the-hook-book.pdf" download>Download PDF</a>'
                 '<a href="the-hook-book.epub" download>Download EPUB</a></p>')
    if page == "atlas":
        body = body.replace("<!-- atlas -->", "")
        filters = "".join(
            f'<div><label for="filter-{field}">{label}</label>'
            f'<select id="filter-{field}" data-field="{field}"><option value="">Any</option>' +
            "".join(f'<option>{escape(value)}</option>'
                    for value in sorted({row[field] for row in BOOK["techniques"]})) +
            "</select></div>" for field, label in FIELDS.items()
        )
        controls = ('<form id="atlas-controls" hidden><label>Filter techniques'
                    '<input type="search" id="atlas-query" placeholder="Try JVMTI or fishhook"></label>'
                    f'<div class="filters">{filters}</div><button type="reset">Clear filters</button>'
                    '<p id="atlas-count" role="status"></p></form>')
        body = re.sub(r'<(?:section|div)\b(?=[^>]*class="technique-card")', lambda match: controls + match[0], body, count=1)
        require(controls in body, "Atlas controls could not be inserted")
    toc = f'<aside class="toc" aria-label="On this page"><p>On this page</p>{on_page}</aside>' if on_page else ""
    return f'''<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>{escape(title)} | The Hook Book</title><link rel="stylesheet" href="book.css"><script src="book.js" defer></script>
</head><body data-page="{escape(page)}">
<a class="skip" href="#content">Skip to content</a>
<header class="top"><a class="brand" href="index.html">Spear &amp; Shield <span>The Hook Book</span></a>
<form action="search.html" role="search"><label class="sr-only" for="site-query">Search the book</label>
<input type="search" id="site-query" name="q" placeholder="Search the book"><button>Search</button></form></header>
<div class="layout"><details class="sidebar"><summary>Contents</summary>
<nav aria-label="Book contents">{"".join(sections)}</nav></details>
<main id="content" tabindex="-1">{body}{onward}<footer>Preview {BOOK["version"]} · <a href="edition.html">Editions and errata</a></footer></main>{toc}
</div></body></html>'''


def build():
    validate_catalog()
    parsed = {page: read_page(page) for page in PAGES}
    titles = {page: inlines(headings[0][2]) for page, (_, headings) in parsed.items()}
    ids = {page: {heading[1][0] for heading in headings} for page, (_, headings) in parsed.items()}
    roots = {page: headings[0][1][0] for page, (_, headings) in parsed.items()}
    require(len(set(roots.values())) == len(roots), "Duplicate chapter anchor")

    def global_id(page, anchor):
        return roots[page] if not anchor or anchor == roots[page] else roots[page] + "--" + anchor

    def convert(page, combined):
        document = copy.deepcopy(parsed[page][0])
        for node in walk(document):
            if node["t"] == "Header" and combined:
                attr = node["c"][1]
                attr[0] = global_id(page, attr[0])
            if node["t"] != "Link":
                continue
            target = node["c"][2]
            uri = urlsplit(target[0])
            if uri.scheme:
                require(uri.scheme == "https", f"Unexpected link scheme: {target[0]}")
                continue
            dest = page
            if uri.path:
                resolved = posixpath.normpath(posixpath.join(posixpath.dirname(page), uri.path))
                require(resolved.endswith(".md") and resolved[:-3] in parsed,
                        f"Missing page linked by {page}: {target[0]}")
                dest = resolved[:-3]
            anchor = unquote(uri.fragment)
            require(not anchor or anchor in ids[dest], f"Bad anchor on {page}: {target[0]}")
            target[0] = "#" + global_id(dest, anchor) if combined else (
                (filename(dest) if uri.path else "") + ("#" + anchor if anchor else "")
            )
        return document

    OUT.mkdir(exist_ok=True)
    for asset in ("book.css", "book.js"):
        shutil.copyfile(ROOT / "assets" / asset, OUT / asset)

    search = []
    combined = {"pandoc-api-version": parsed["index"][0]["pandoc-api-version"], "meta": {}, "blocks": []}
    for page in PAGES:
        site = convert(page, False)
        headings = parsed[page][1]
        fragment = pandoc(json.dumps(site), "-f", "json", "-t", "html5")
        title = titles[page]
        (OUT / filename(page)).write_text(render_site(page, title, fragment, headings, titles))
        searchable = copy.deepcopy(site)
        searchable["blocks"] = [block for block in site["blocks"] if block["t"] != "CodeBlock"]
        paragraphs = re.sub(r"\s+", " ", pandoc(json.dumps(searchable), "-f", "json", "-t", "plain"))
        search.append({"title": title, "href": filename(page), "text": paragraphs.strip()})
        combined["blocks"].extend(convert(page, True)["blocks"])
    (OUT / "search.html").write_text(render_site("search", "Search the book",
        '<h1>Search the book</h1><p id="search-count" role="status">Enter a query above.</p>'
        '<ul id="search-results"></ul><noscript>Book search requires JavaScript.</noscript>', [], titles))
    data = json.dumps({"pages": search, "techniques": BOOK["techniques"]}, ensure_ascii=True)
    with (OUT / "book.js").open("a") as js:
        js.write(f"\nstartBook({data});\n")

    content = json.dumps(combined)
    print_fragment = pandoc(content, "-f", "json", "-t", "html5")
    cover = ('<section class="print-cover"><p>The Hook Book</p><h1>Spear &amp; Shield</h1>'
             f'<p>Technical reference · Preview {BOOK["version"]}</p></section>')
    print_toc = "<section class=\"print-contents\"><h1>Contents</h1><ol>" + "".join(
        f'<li><a href="#{roots[page]}">{escape(titles[page])}</a></li>' for page in PAGES[1:]
    ) + "</ol></section>"
    (OUT / "print.html").write_text(
        '<!doctype html><html lang="en"><meta charset="utf-8"><title>Spear &amp; Shield</title>'
        f'<link rel="stylesheet" href="book.css"><body class="print">{cover}{print_toc}<main>{print_fragment}</main></body></html>')
    pandoc(content, "-f", "json", "-t", "epub3", "--toc", "--toc-depth=1",
           "--metadata", f'title={BOOK["title"]}', "--metadata", f'subtitle={BOOK["subtitle"]}',
           "--metadata", "lang=en", "--metadata", f'identifier=urn:hook-book:{BOOK["version"]}',
           "--css", str(ROOT / "assets/epub.css"), "--output", str(OUT / "the-hook-book.epub"))
    print(f"Built {len(PAGES)} shared pages, {len(BOOK['techniques'])} atlas entries, EPUB and print HTML.")


if __name__ == "__main__":
    build()
