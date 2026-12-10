# Dynamic binary instrumentation and translated execution {#dynamic-binary-instrumentation}

Dynamic binary instrumentation observes or instruments executable instructions as they run. A translator can decode a block once and execute it many times. A translation callback and an execution callback therefore answer different questions.

## Origin

**Documented.** Bruening, Garnett and Amarasinghe described DynamoRIO's client infrastructure in 2003. Nethercote and Seward described Valgrind's translation and shadow-value approach in 2007. QEMU exposes a TCG plugin interface that distinguishes translation callbacks from execution callbacks. These references document distinct implementations and design choices. [DYNAMORIO-2003](../references.md#dynamorio-2003) · [VALGRIND-2007](../references.md#valgrind-2007) · [QEMU-TCG-PLUGIN](../references.md#qemu-tcg-plugin)

## Example

**Observed with QEMU 11.1.2 on arm64 macOS.** A self-owned x86 guest has two possible paths. The plugin registers observation for one instruction address on each path. The fixture's A image writes 42 to guest RAM; the B image writes 43. The A image executed with and without the observer and reported the same guest marker and value. With each instrumented image, the taken address recorded one translation and two executions; the other recorded zero for both. Those counts are scoped to two addresses in this fixture. [Experiment record](../experiments.md#qemu-observation)

```sh
python3 experiments/qemu-observation/run.py
```

The fixture requires QEMU with TCG plugin support, matching public plugin headers, GLib development headers and pkg-config, Clang and `llvm-objcopy`. Set `QEMU_PLUGIN_INCLUDE` and `LLVM_OBJCOPY` if the dependencies are outside their default locations.

**Observed process instrumentation in an ARM64 Alpine Linux guest.** Valgrind 3.25.1 and its Lackey tool run inside a hardware-accelerated QEMU guest on macOS. An owned executable selects one of two paths. A calls the target function three times and writes three 4-byte values to the target cell. B calls the sibling once and writes once to its separate cell. Lackey reports target function counts of three and zero and the expected stores to each named address. The plain and instrumented processes print the same result for each input. [Experiment record](../experiments.md#linux-dbi-lackey)

```sh
BOOK_ALPINE_DIR="$ALPINE_FILES" sh experiments/linux-dbi-lackey/run.sh
```

The runner needs QEMU with HVF on Apple silicon, Clang, LLD, LLVM nm, and Python 3. Provide the arm64 Alpine 3.22.8 `vmlinuz-virt` from the release-specific netboot directory, the matching minirootfs and its SHA-256 file, and the `valgrind-3.25.1-r1.apk` package. The disposable guest has no network device or persistent disk. [ALPINE-3228-BOOT](../references.md#alpine-3228-boot) · [ALPINE-3228-ROOT](../references.md#alpine-3228-root) · [ALPINE-VALGRIND](../references.md#alpine-valgrind)

## Mechanism

```text
Baseline  guest instruction stream ---> translated execution ---> guest result
Observed  stream ---> block translation ---> translated execution ---> same result
                              |                     |
                     translation record       instruction dispatch record
```

A dynamic translator resolves guest or application instructions into a code-cache representation. A client can request events while that representation is produced and when selected execution points are reached. Repeated translation, shared blocks, or discarded code can change translation counts independently of executions. A block-level record does not establish the fate of every instruction inside it. QEMU's plugin documentation also distinguishes execution dispatch from architectural completion when an instruction faults. [QEMU-TCG-PLUGIN](../references.md#qemu-tcg-plugin)

Process DBI frameworks and full-system emulators have different scope and deployment. A process framework commonly works within a particular native process and has its own ABI, cache, signal and thread rules. QEMU TCG translates the emulated machine's instructions. A program may run under a different accelerator that does not execute through TCG. The presence of a QEMU process or a plugin package leaves the active accelerator and actual observer unknown. The process experiment fixes HVF as the only VM accelerator and runs Lackey inside the Linux guest. The named-call counter and memory-access records come from Valgrind's application translation rather than a host TCG plugin. [QEMU-ACCELERATORS](../references.md#qemu-accelerators) · [VALGRIND-LACKEY](../references.md#valgrind-lackey)

```text
Host   QEMU with HVF -> Linux guest
Guest  plain application ---------------> baseline output
       application -> Valgrind -> Lackey counts and store events
                              -> application output
```

## Detection

```text
[Approved artifact and expected guest addresses]
                           |
                           v
[Authorized translator client] ---> [translation records + execution callbacks]
                                                |
                                        [independent output]
```

Use the translated address, image identity, event granularity, thread or vCPU and observer configuration. A translation record can show that code was decoded. A callback tied to one instruction supports a dispatch claim for that address. Record output from the fixture or a second observation if architectural state or return values matter. The translator and host process are part of the trust boundary.

For Lackey, the named count depends on symbol availability. A zero in a stripped image does not establish an unexecuted function. The fixture retains symbols and independently matches the access trace against the two known data addresses and access widths. A position-independent application would also need load-address attribution. [VALGRIND-LACKEY](../references.md#valgrind-lackey)

Profilers, coverage tools and memory checkers are common legitimate users of instrumentation. A code-cache address, a module name, or changed performance is insufficient to infer interference. Untranslated, excluded or accelerated execution can stay outside a particular client's observation. Self-modifying code, concurrent execution and runtime-generated code require explicit invalidation and identity rules.

## Lifecycle and limits

Match headers and runtime API versions, respect ephemeral callback handles, and collect counters before concluding a session. The TCG fixture checks original guest behavior with and without the plugin and repeats with a different branch. The process fixture checks plain and instrumented execution of both paths and then powers off its temporary guest. Its Linux result does not establish process DBI compatibility on Windows, native macOS, iOS or Android. Neither test measures performance, concurrent instrumentation or live code replacement. Compare with [VM memory observation](vm-introspection.md) and [native debugger stops](macos-breakpoints.md).
