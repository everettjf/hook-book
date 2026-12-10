# Spear & Shield

**The Hook Book** · 矛与盾

An English technical reference on interception and defensive observation across Windows, macOS, iOS, and Android.

Read the [published website](https://asp.run/hook-book/) or start with [the repository reading guide](docs/index.md), browse the [coverage matrix](docs/coverage.md), or consult the [research baseline](docs/baseline.md). Technique and source identifiers live in [the catalog](catalog/book.json).

## Build locally

Requires Python 3.11 or newer, Pandoc 3.x, and Node.js 22 or newer.

```sh
npm ci
npx playwright install chromium
npm run verify
npm run serve
```

Open http://127.0.0.1:4173. The build writes the static website to `dist/`. Set `BOOK_CHROME` to an existing Chromium or Chrome executable to use it in place of Playwright's Chromium. Use `npm run build` to generate the site without Chromium. Static hosting can serve the directory from a subpath.

## Maintain the book

Write substantive content once in `docs/`. Register pages, identifiers, ordered chapters, and sources in `catalog/book.json`. Keep evidence and runnable fixtures in `experiments/`. A chapter revision that changes a factual claim should update its source or experiment record.

Run `python3 scripts/check-references.py` with curl for a TSV report of catalog link responses and redirects. The [reference audit record](docs/references.md#link-audit) records access failures and redirects that changed the catalog.

Run the macOS experiment with `sh experiments/macos-objc-imp/run.sh`. Run the iOS simulator-target binary inspection with `sh experiments/ios-imported-binding/run.sh`. Set `BOOK_SIMULATOR_ID` to a booted simulator ID to also run the unmodified executables.

The Android fixture uses an explicitly selected dedicated API 35 arm64 emulator, JDK 21, Android build tools 35.0.1 and NDK 29.0.14206865. Set `ANDROID_HOME`, `JAVA_HOME`, and `ANDROID_SERIAL`, then run `sh experiments/android-art-method/run.sh`. The same emulator and JDK can run the Binder fixture with `sh experiments/android-binder-boundary/run.sh`.

Run the x64 PE import and forwarded-export inspection with `sh experiments/windows-pe-binding/run.sh`. The fixture uses Clang, LLD, LLVM object tools, and `strings`. It builds and inspects Windows-target artifacts.

The load-time interposition fixture runs with `sh experiments/macos-dyld-interposition/run.sh`. For Android native fixtures, run `sh experiments/android-jni-binding/run.sh` and `sh experiments/android-elf-binding/run.sh` with the SDK and emulator settings described above. The ELF fixture can also run in inspection-only mode without `ANDROID_SERIAL`.

See [experiments and environment records](docs/experiments.md) for the debugger, forwarding, CLR JIT, Android app tracing and Win32 window fixtures and their reproduction commands.

## License

Original prose, diagrams, and editorial material are licensed under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Original examples, experiment fixtures, website code and styles, and build scripts use the [MIT License](LICENSE). Third-party material retains its original terms. See [licensing and attribution](docs/license.md) for the scope and preferred credit.
