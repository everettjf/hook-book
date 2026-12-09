# Repository and research baseline {#baseline}

The December 2026 audit started in an article workspace whose root had no Git metadata. The workspace and usual local checkout locations yielded no project matching `the-hook-book` or `hook-book`. The authenticated GitHub account and its accessible repository listing provided no existing match. GitHub search also returned unrelated projects. A checkout or private repository outside those search boundaries may still exist.

The new `hook-book` working tree began from an empty Git repository. There was no project README, catalog, chapter, script, or Git history available to audit or migrate. Adjacent repositories concern other projects. If a legacy checkout becomes available, compare its identifiers, sources, results, and build conventions before importing anything.

## Implementation order

1. Establish stable identifiers, evidence labels, and a coverage matrix with visible gaps.
2. Develop one representative technique chapter per platform. Capture the macOS dispatch experiment and inspect and run unmodified iOS simulator-target binaries, and test documented ART events on an Android emulator.
3. Generate the static site, EPUB, and PDF from one ordered Markdown collection. Validate navigation, anchors, filters, and output.
4. Review the preview edition for evidence and publishability. Device and runtime gaps remain listed in the experiment log.
5. Expand first around supported interfaces, then around versioned historical and runtime-specific evidence.

## Evidence record

**Documented** identifies a claim supported by a primary interface, specification, paper, or pinned implementation. An implementation snapshot establishes behavior of that revision. **Inference** identifies an interpretation drawn from that evidence. **Observed** requires a recorded execution or artifact inspection. **Candidate** identifies a research target. Each open question states the evidence needed to close it.

Source access dates are distinct from publication or document-update dates. The bibliography distinguishes platform interfaces, implementation snapshots, and historical publications. Several upstream endpoints were blocked by the browser fetcher. The Detours tag and AOSP implementation were checked through Git or raw Gitiles. The fishhook citation uses the actual commit resolved from upstream rather than the initially guessed abbreviated revision.
