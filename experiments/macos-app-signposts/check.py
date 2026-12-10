from pathlib import Path
import sys
from xml.etree import ElementTree as ET


def table(path, mnemonics):
    root = ET.parse(path)
    node, = root.findall("node")
    columns = [column.text for column in node.findall("schema/col/mnemonic")]
    lookup = {element.attrib["id"]: element for element in node.iter() if "id" in element.attrib}
    for row in node.findall("row"):
        assert len(columns) == len(row), (columns, len(row))
        values = dict(zip(columns, row))
        yield [lookup[element.attrib["ref"]] if "ref" in element.attrib else element
               for element in (values[mnemonic] for mnemonic in mnemonics)]


def fixture_rows(path, mnemonics):
    for subsystem, category, *record in table(path, ("subsystem", "category", *mnemonics)):
        if subsystem.text == "org.hookbook.signpost" and category.text == "OwnedFixture":
            yield record


directory, phase = Path(sys.argv[1]), sys.argv[2]
target = ET.parse(directory / f"{phase}-toc.xml").find("run/info/target/process")
assert target is not None and target.get("name") == "BookSignpost", target
assert target.get("type") == "launched" and target.get("return-exit-status") == "0", target.attrib
pid = target.attrib["pid"]
enabled = phase == "enabled"
stdout = (directory / f"{phase}.stdout").read_text().strip()
assert stdout == f"signpost={str(enabled).lower()} first=6 second=10", stdout

events = []
for process, kind, identifier, name in fixture_rows(
    directory / f"{phase}-os-signpost.xml", ("process", "event-type", "identifier", "name")
):
    assert process.findtext("pid") == pid, process.attrib
    events.append((kind.text, identifier.text, name.text))

intervals = []
for start, end, identifier, name in fixture_rows(
    directory / f"{phase}-OSSignpostIntervals.xml", ("process", "end-process", "identifier", "name")
):
    assert start.findtext("pid") == end.findtext("pid") == pid, (start.attrib, end.attrib)
    intervals.append((identifier.text, name.text))

if enabled:
    assert len(events) == 5, events
    first, second = events[0][1], events[1][1]
    assert first and second and first != second, events
    assert events == [
        ("Begin", first, "Book work"), ("Begin", second, "Book work"),
        ("Event", first, "Book checkpoint"), ("End", first, "Book work"),
        ("End", second, "Book work"),
    ], events
    assert sorted(intervals) == sorted([(first, "Book work"), (second, "Book work")]), intervals
else:
    assert not events and not intervals, (events, intervals)

print(f"{phase}: {stdout}, raw_events={len(events)}, modeled_intervals={len(intervals)}")
for kind, identifier, name in events:
    print(f"{kind:5} id={identifier} name={name}")
