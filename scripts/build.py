#!/usr/bin/env python3
import copy
import datetime
from html import escape
from html.parser import HTMLParser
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
SECTIONS = {**BOOK["reading"], **BOOK["reference"]}
READING = [page for section in BOOK["reading"].values() for page in section]
PAGES = ["index", *(page for section in SECTIONS.values() for page in section)]
FIELDS = {
    "platform": "Platform", "mechanism": "Mechanism", "architecture": "Architecture",
    "permission": "Permission", "version": "Version", "research": "Research status",
    "experiment": "Experiment status", "signal": "Detection signal",
}
SLUG = re.compile(r"[a-z0-9]+(?:-[a-z0-9]+)*\Z")
EVIDENCE = {
    "linux-dbi-lackey": "Application results and selected data stores verified.",
    "android-static-dex": "input=3 score=7 sibling=13",
    "android-apk-namespace": "imported=7 control=13 resolved_lookup_matches_slot=1 slot_permissions=r--p",
    "macos-library-validation": "mapping process and mapped file (non-platform) have different Team IDs",
    "apple-networkextension-surfaces": "compiler: 'NEURLFilterManager' is only available in macOS 26.0 or newer",
    "apple-shared-cache": "platform=1 cache_path=1 cache_header=0 stat=present",
    "windows-delay-load": "unload_result=0 loaded=1 restored=0",
    "windows-delay-native": (
        "os=Microsoft Windows Server 2025 Datacenter version=10.0.26100",
        "build_unload=0",
        "delay_directory_size=64 unload_iat_present=0",
        "unload_result=0 loaded=1 restored=0",
        "build_unload=1",
        "delay_directory_size=64 unload_iat_present=1",
        "unload_result=1 loaded=0 restored=1",
        "third=10 loaded=1 owner=provider changed=1",
        "final_unload_result=1 loaded=0 restored=1",
        "fixture_exit=0",
    ),
    "windows-object-handle-controls": (
        "open_narrow granted=0x00101000 same_child=1 wait=258 set_priority=0 error=5",
        "duplicate_narrow granted=0x00101000 same_child=1 wait=258 set_priority=0 error=5",
        "duplicate_same granted=0x00103200 same_child=1 wait=258 set_priority=1 error=0",
        "existing_wide granted=0x00103200 same_child=1 wait=258 set_priority=1 error=0",
        "child_exit=23 handles_closed=1",
    ),
    "windows-com-dispatch": "provider_calls=5 wrapper_calls=2 wrapper_destroyed=1 provider_destroyed=1",
    "windows-dispatch-native": (
        "os=Microsoft Windows Server 2025 Datacenter version=10.0.26100",
        "fixture=pe-forwarder",
        "book_score (forwarded to provider.book_score)",
        "facade_loaded=1 provider_loaded=1 lookups_agree=1 slot_matches=1 provider_owns_import=1",
        "forwarded=6 direct_local=13",
        "forwarder_exit=0",
        "fixture=com",
        "apartment=STA deployment=in-process",
        "baseline=6 wrapped=6 direct=6 control=13 after_release=6",
        "canonical_identity=1 distinct_provider=1 unsupported=1 error_preserved=1",
        "provider_calls=5 wrapper_calls=2 wrapper_destroyed=1 provider_destroyed=1",
        "com_exit=0",
    ),
    "windows-cfg-artifact": (
        "object=guarded gfids_section=1 guard_dispatch_relocation=1",
        "neither: header_guard=0 guard_flags=0x0 fid_count=0 indirect=register_rax",
        "compiler_only: header_guard=0 guard_flags=0x100 fid_count=0 indirect=guard_dispatch_cell",
        "linker_only: header_guard=1 guard_flags=0x10500 fid_count=5 indirect=register_rax",
        "both: header_guard=1 guard_flags=0x10500 fid_count=4 indirect=guard_dispatch_cell",
    ),
    "windows-x64-unwind": (
        "0x05: ALLOC_SMALL size=32",
        "0x01: PUSH_NONVOL reg=RBX",
        "after_push caller_ip=1 caller_sp=1 rbx=1",
        "epilog caller_ip=1 caller_sp=1 rbx=1",
        "in_image_gap registration=success lookup=absent",
        "private_sample lookup: before=absent registered=present removed=absent",
    ),
    "windows-x64-unwind-native": (
        "os=Microsoft Windows Server 2025 Datacenter version=10.0.26100",
        "after_push caller_ip=1 caller_sp=1 rbx=1",
        "in_image_gap registration=success lookup=absent",
        "private_sample lookup: before=absent registered=present removed=absent",
        "live caller reconstruction: frames=2 caller_ip=1 caller_sp=1 rbx=1",
        "live normal return: result=6 captures=1",
        "live_fixture_exit=0",
    ),
    "windows-entry-detour": "entry_changed=1 entry_restored=1",
    "windows-entry-native": (
        "os=Microsoft Windows Server 2025 Datacenter version=10.0.26100",
        "MinHook v1.3.4 c3fcafdc10146beb5919319d0683e44e3c30d537",
        "optimization=/Od",
        "optimization=/O2",
        "2 book_score",
        "baseline imported=6 resolved=6 control=13 wrapper_calls=0 provider_calls=2",
        "enabled imported=7 resolved=7 control=13 wrapper_calls=2 provider_calls=4",
        "disabled imported=6 resolved=6 control=13 wrapper_calls=2 provider_calls=6",
        "entry_changed=1 entry_restored=1",
        "fixture_exit=0",
    ),
    "windows-hotpatch-layout": (
        "Verified baseline return and prepared entry nop for both architectures.",
        "Verified ARM64 unchanged entry instructions and input-section-dependent padding.",
    ),
    "windows-veh": "observer=0,1,1 completed=3",
    "windows-debug-events": "child mode=debug returned=2 callback_counts=0,1 removed=1",
    "windows-exception-native": (
        "os=Microsoft Windows Server 2025 Datacenter version=10.0.26100",
        "image_version=20261207.335.1 admin_token=True",
        "observer=0,1,1 completed=3",
        "child mode=plain returned=2 callback_counts=1,2 removed=1",
        "debug marker=1 first_chance=1 initial_thread=1 disposition=DBG_CONTINUE",
        "debug marker=2 first_chance=1 initial_thread=1 disposition=DBG_EXCEPTION_NOT_HANDLED",
        "child mode=debug returned=2 callback_counts=0,1 removed=1",
        "debug handled=1 passed=1 last_chance=0 exit_event=0",
        "parent mode=debug process_signaled=1 child_exit=0",
    ),
    "windows-etw-native": (
        "os=Microsoft Windows Server 2025 Datacenter version=10.0.26100",
        "image_version=20261129.326.1 admin_token=True",
        "marker=1 enabled=0 write_status=0",
        "marker=2 enabled=1 write_status=0",
        "marker=3 enabled=0 write_status=0",
        "stop_status=0 lost_events=0",
        "process_trace_status=0 close_trace_status=0 received=0,1,0",
        "provider_notifications enabled=1 disabled=1",
        "run=2",
        "fixture_exit=0",
    ),
    "windows-etw": (
        "trace_file_present=0",
        "open_trace_status=5",
        "provider_notifications enabled=0 disabled=0",
        "readable_non_etl file_readable=1 open_trace_status=5",
        "wine_stub EtwEventWrite messages=3",
        "wine_stub OpenTraceW messages=1",
        "fixture_exit=7",
    ),
    "macos-app-signposts": (
        "baseline: signpost=false first=6 second=10, raw_events=0, modeled_intervals=0",
        "enabled: signpost=true first=6 second=10, raw_events=5, modeled_intervals=2",
        "restored: signpost=false first=6 second=10, raw_events=0, modeled_intervals=0",
    ),
    "macos-event-observation": (
        "Quartz inventory status=0",
        "phase=local_enabled route=appkit-queue tap=0 app=1 monitor=1",
    ),
    "android-art-redefinition": "control_after_denial=6",
    "android-art-aot": (
        "Simpleperf version 1.build.12960925",
        "profileable_shell=true",
        "effective_filter=speed",
        "<fixture>/oat/arm64/base.odex  org.hookbook.artprofile.SampleActivity.sampleScore",
        "effective_filter=verify",
        "[JIT app cache]",
        "complete score=8355840 exercised=true",
        "Fixture package and sampling file removed",
    ),
    "clr-rejit": (
        "baseline: exit=210 markers=(0, 6, 0, 0)",
        "baseline: exit=1234 markers=(0, 6, 0, 0)",
        "transformed: (3, 0, 1, 1)",
        "after target revert: (0, 3, 1, 1)",
        "PROFILER TEST PASSES",
    ),
    "clr-jit-boundary": "Observed one surviving call instruction and one single-block inlinee.",
    "windows-message-hooks": (
        "retrieved=1 first=1 second=1 unhooked=1 restored=1",
        "noremove_first=1 noremove_second=1 removal_order=21",
    ),
    "windows-messages-native": (
        "os=Microsoft Windows Server 2025 Datacenter version=10.0.26100",
        "embedded_common_controls=6.0.0.0",
        "retrieved=1 first=1 second=1 unhooked=1 restored=1",
        "noremove_first=1 noremove_second=1 removal_order=21",
        "queue_exit=0",
        "baseline=6 wrapped=7 sibling=6 control=13 restored=6 base=4 callback=1",
        "window_exit=0",
    ),
    "windows-window-subclass": "baseline=6 wrapped=7 sibling=6 control=13 restored=6 base=4 callback=1",
    "windows-pe-binding": "Forwarded import and direct local control verified (process exit 0).",
    "macos-objc-forwarding": "redirects=1 invocations=1",
    "macos-breakpoint": "stop reason = breakpoint 1.1",
    "apple-mach-exception-delivery": "restored=7 breakpoint_ports=0 received=1",
    "macos-dyld-interposition": (
        "layout=fixup_chains",
        "layout=no_fixup_chains",
        "__DATA_CONST,__got bind libBookProvider/_book_score",
        "__DATA,__la_symbol_ptr lazy-bind libBookProvider/_book_score",
        "target_image=libBookInterpose.dylib exact_symbol=counted_score",
        "wrapper_calls=1 provider_calls=1",
    ),
    "macos-objc-imp": (
        "restored value=6",
        "Objc message: _objc_msgSendSuper2",
        "inheritance baseline lookup=shared_base_record",
        "inheritance local_override base=7 left=8 child=8 right=7 override=43 super=7",
        "inheritance recovery values_restored=1 own_left=1 child_uses_left_record=1",
    ),
    "ios-swift-dispatch": (
        "unoptimized generic=indirect_witness distinct_native_entry=1",
        "optimized generic=specialized_arithmetic shared_native_address=",
        "stub for: _swift_getFunctionReplacement",
        "stub for: _swift_getOrigOfReplaceable",
        "dynamic=7 original=1 replacement=1",
    ),
    "ios-object-dispatch": "calls=2 released=1",
    "ios-signing-artifacts": (
        "Host platform=IOS arch=arm64",
        "Host platform=IOSSIMULATOR arch=arm64",
        "host_profile=absent extension_profile=absent",
        "Claimed.app signed_get_task_allow=true same_info_plist=1 same_text=1 different_cdhash=1",
        "Action.appex changed_nested_plist=detected",
        "Changed.app changed_nested_plist=detected",
        "original_nested_plist_restored=1",
    ),
    "ios-app-extension": (
        "NSExtension.NSExtensionPointIdentifier=com.apple.ui-services",
        "Unselected action: sheet dismissed (1)",
        "Completed action: nonce and distinct extension PID verified (2)",
        "Cancelled action: returned to activity sheet without completion (1)",
        "Fixture and test runner removed",
    ),
    "ios-mach-exception-inventory": "stop reason = breakpoint 1.1",
    "ios-imported-binding": (
        "restored=6 slot=provider wrapper_calls=1 provider_calls=4",
        "Verified offline device targets: arm64 ordinary bind, arm64e authenticated bind",
    ),
    "android-method-tracing": (
        "trace_version=3 clock=dual record_bytes=14 vm=art pid_matches=1 overflow=false",
        "exceptionalExit:unwind catchFixtureException:return",
        "outside trace: beforeTrace=0 afterTrace=0",
        "Fixture package absent after run",
    ),
    "android-art-method": (
        "observed-target result=6 events=1",
        "scoped-exception normal_exits=1 exceptional_exits=1 last_normal_return=6",
        "unsubscribed-worker result=6 events=3",
        "scoped-restored original_exception=true events=3",
        "attachment denied for non-debuggable control",
        "Fixture package absent after both runs",
    ),
    "android-ebpf-counter": (
        "map_create_error=13",
        "CONFIG_BPF_SYSCALL=y",
        "loaded_unattached count=0",
        "attached_owned_gettid count=1",
        "attached_owned_getpid count=1",
        "attached_other_tgid_gettid count=1",
        "detached_owned_gettid count=1",
        "fixture_file_removed=1 adb_shell_restored=1",
    ),
    "android-tracefs-uprobes": (
        "CONFIG_UPROBE_EVENTS=y",
        "identical_copy=1 separate_inode=1",
        "matched_entry=1 matched_return=1 other_probe_records=0",
        "disabled_records=0 removed_records=0 probes_deleted=1 instance_removed=1",
        "fixture_files_removed=1",
    ),
    "android-kernel-observation": "sched_switch:",
    "android-ptrace-signals": "tracee mode=traced tracer_before=parent tracer_after=none signal_counts=0,1,2",
    "android-ptrace-apk": (
        "adb_shell_uid=2000 selinux=Enforcing",
        "signal_counts=0,0,0",
        "manifest_debuggable=false",
        "manifest_debuggable=true",
        "dumpable=1 sigusr1_blocked=1 context=u:r:untrusted_app",
        "tracee mode=traced tracer_before=parent tracer_after=none signal_counts=0,1,2",
        "native_exit=0",
        "Both APKs contained the same DEX and native executable",
        "Fixture package removed",
        "native_uid=2000 dumpable=1 sigusr1_blocked=0 context=u:r:shell:s0",
    ),
    "apple-hypervisor-exits": (
        "without_entitlement vm_create=0xfae94007",
        "protected ec=0x24",
        "protected_neighbor ec=0x24",
        "resumed_neighbor ec=0x16",
        "rerun_original ec=0x16",
        "teardown_complete=1 vm_recreated=1",
    ),
    "qemu-observation": "guest_pc=0x7c40 translated=1 executed=2",
    "android-class-loading": "distinct_loaders=true",
    "android-app-trace": "restored: enabled=false result=6 control=8",
    "android-elf-binding": "restored score=6 control=13",
    "android-jni-binding": "native_thread_lookup=app_class_missing bootstrap_control=found global_ref_call=13",
    "android-jni-defining-loaders": (
        "package:com.google.android.art versionCode:350820300",
        "APK and separate DEX builds used byte-identical Score class inputs",
        "APK asset contains the same DEX used in shell ART",
        "same_binary_name=true distinct_classes=true",
        "baseline app=6 second=6",
        "wrapped app=6 second=7",
        "restored app=6 second=6",
        "unregistered app=6 second=UnsatisfiedLinkError named_calls=7 wrapper_calls=1",
        "Fixture package removed",
    ),
    "android-binder-boundary": "Correlated oneway kernel events: local=0 remote_submission=1 remote_receipt=1",
    "android-binder-effects": (
        "SDK=35 ABI=arm64-v8a build-tools=35.0.1",
        "adb_shell_uid=2000 selinux=Enforcing",
        "effects baseline request=101 reply=202 persisted=202",
        "worker request=102 checkpoint=before_write",
        "effects request=102 reply=DeadObjectException",
        "effects request=102 persisted=0",
        "worker request=103 checkpoint=write_confirmed",
        "effects request=103 reply=DeadObjectException",
        "effects request=103 persisted=206",
        "effects recovery baseline=202 before_write=0 after_write=206 score=6",
        "Fixture package removed",
    ),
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
    require(len(SECTIONS) == len(BOOK["reading"]) + len(BOOK["reference"]),
            "Reading and reference section names must be distinct")
    require(len(set(map(filename, PAGES))) == len(PAGES), "Pages need unique output names")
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
    if page == "license":
        notice = (ROOT / "LICENSE").read_text().rstrip()
        markdown = markdown.replace("<!-- mit-license -->", f"```text\n{notice}\n```")
    parsed = json.loads(pandoc(markdown, "-f", "markdown", "-t", "json"))
    for node in walk(parsed):
        if node["t"] == "CodeBlock" and "evidence" in node["c"][0][1]:
            key = dict(node["c"][0][2])["file"]
            evidence = (ROOT / "experiments" / key / "observed.txt").read_text()
            markers = EVIDENCE[key]
            if isinstance(markers, str):
                markers = (markers,)
            require(all(marker in evidence for marker in markers), f"Incomplete evidence: {key}")
            node["c"] = [["", ["text"], []], evidence.rstrip()]
    headings = [node["c"] for node in walk(parsed) if node["t"] == "Header"]
    require(sum(heading[0] == 1 for heading in headings) == 1, f"Expected one page title: {page}")
    ids = [heading[1][0] for heading in headings]
    require(len(ids) == len(set(ids)), f"Duplicate heading ID: {page}")
    if page.startswith("techniques/"):
        sections = {inlines(items) for level, _, items in headings if level == 2}
        missing = {"Origin", "Example", "Mechanism", "Detection"} - sections
        require(not missing, f"Missing technique sections in {page}: {', '.join(sorted(missing))}")
    return parsed, headings


def inlines(items):
    return "".join(node["c"] if node["t"] == "Str" else " "
                   for node in walk(items) if node["t"] in {"Str", "Space", "SoftBreak"})


class SearchDocument(HTMLParser):
    heading_tags = {"h1", "h2", "h3", "h4", "h5", "h6"}
    block_tags = {"br", "dd", "dt", "li", "p", "pre", "td", "th", "blockquote"}

    def __init__(self, fragment):
        super().__init__()
        self.sections = []
        self.heading = False
        self.feed(fragment)
        self.close()

    def handle_starttag(self, tag, attributes):
        if tag in self.heading_tags:
            anchor = dict(attributes).get("id", "") if tag != "h1" else ""
            self.sections.append((anchor, [], []))
            self.heading = True
        elif tag in self.block_tags and self.sections:
            self.sections[-1][2].append(" ")

    def handle_endtag(self, tag):
        if tag in self.heading_tags:
            self.heading = False
        elif tag in self.block_tags and self.sections:
            self.sections[-1][2].append(" ")

    def handle_data(self, data):
        if self.sections:
            _, title, body = self.sections[-1]
            (title if self.heading else body).append(data)

    def index(self):
        return [{"anchor": anchor, "heading": " ".join("".join(heading).split()) if anchor else "",
                 "text": " ".join("".join(body).split())}
                for anchor, heading, body in self.sections]


def render_site(page, title, body, headings, titles):
    sections = []
    for name, paths in SECTIONS.items():
        links = []
        for path in paths:
            current = ' aria-current="page"' if path == page else ''
            links.append(f'<a href="{filename(path)}"{current}>{escape(titles[path])}</a>')
        sections.append(f'<div class="nav-group"><p>{escape(name)}</p>{"".join(links)}</div>')
    on_page = "".join(f'<a href="#{escape(attr[0])}">{escape(inlines(items))}</a>'
                      for level, attr, items in headings if level == 2)
    if page in {"atlas", "references"}:
        on_page = ""
    onward = ""
    if page in READING[:-1]:
        next_page = READING[READING.index(page) + 1]
        onward = f'<p class="onward">Continue reading <a href="{filename(next_page)}">{escape(titles[next_page])}</a></p>'
    if page == "atlas":
        body = body.replace("<!-- atlas -->", "")
        filters = "".join(
            f'<div><label for="filter-{field}">{label}</label>'
            f'<select id="filter-{field}" name="{field}" data-field="{field}"><option value="">Any</option>' +
            "".join(f'<option value="{escape(value)}">{escape(value)}</option>'
                    for value in sorted({row[field] for row in BOOK["techniques"]})) +
            "</select></div>" for field, label in FIELDS.items()
        )
        controls = ('<form id="atlas-controls" autocomplete="off" hidden><label>Filter techniques'
                    '<input type="search" id="atlas-query" name="q" placeholder="Try JVMTI or fishhook"></label>'
                    f'<div class="filters">{filters}</div><button type="reset">Clear filters</button>'
                    '<p id="atlas-count" role="status"></p></form>')
        body = re.sub(r'<(?:section|div)\b(?=[^>]*class="technique-card")', lambda match: controls + match[0], body, count=1)
        require(controls in body, "Atlas controls could not be inserted")
    toc = f'<aside class="toc" aria-label="On this page"><p>On this page</p>{on_page}</aside>' if on_page else ""
    index = {"atlas": "atlas-index.js", "search": "search-index.js"}.get(page)
    index_script = f'<script src="{index}" defer></script>' if index else ""
    return f'''<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>{escape(title)} | The Hook Book</title><link rel="stylesheet" href="book.css">{index_script}<script src="book.js" defer></script>
</head><body data-page="{escape(page)}">
<a class="skip" href="#content">Skip to content</a>
<header class="top"><a class="brand" href="index.html">Spear &amp; Shield <span>The Hook Book</span></a>
<form action="search.html" role="search"><label class="sr-only" for="site-query">Search the book</label>
<input type="search" id="site-query" name="q" placeholder="Search the book"><button>Search</button></form></header>
<div class="layout"><details class="sidebar"><summary>Contents</summary>
<nav aria-label="Book contents">{"".join(sections)}</nav></details>
<main id="content" tabindex="-1">{body}{onward}<footer>Preview {BOOK["version"]} · <a href="edition.html">Editions and errata</a> · <a href="license.html">License</a></footer></main>{toc}
</div></body></html>'''


def build():
    validate_catalog()
    parsed = {page: read_page(page) for page in PAGES}
    titles = {page: inlines(headings[0][2]) for page, (_, headings) in parsed.items()}
    ids = {page: {heading[1][0] for heading in headings} for page, (_, headings) in parsed.items()}
    def convert(page):
        document = copy.deepcopy(parsed[page][0])
        for node in walk(document):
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
            target[0] = (
                (filename(dest) if uri.path else "") + ("#" + anchor if anchor else "")
            )
        return document

    OUT.mkdir(exist_ok=True)
    for asset in ("book.css", "book.js"):
        shutil.copyfile(ROOT / "assets" / asset, OUT / asset)

    search = []
    for page in PAGES:
        site = convert(page)
        headings = parsed[page][1]
        fragment = pandoc(json.dumps(site), "-f", "json", "-t", "html5")
        title = titles[page]
        (OUT / filename(page)).write_text(render_site(page, title, fragment, headings, titles))
        search.append({"title": title, "href": filename(page), "sections": SearchDocument(fragment).index()})
    (OUT / "search.html").write_text(render_site("search", "Search the book",
        '<h1>Search the book</h1><p id="search-count" role="status">Enter a query above.</p>'
        '<ul id="search-results"></ul><noscript>Book search requires JavaScript.</noscript>', [], titles))
    (OUT / "search-index.js").write_text(f"const bookSearchPages = {json.dumps(search, ensure_ascii=True)};\n")
    (OUT / "atlas-index.js").write_text(f"const bookAtlasEntries = {json.dumps(BOOK['techniques'], ensure_ascii=True)};\n")

    print(f"Built {len(PAGES)} book pages and {len(BOOK['techniques'])} atlas entries.")


if __name__ == "__main__":
    build()
