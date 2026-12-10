# Android kernel tracepoints, probes and eBPF {#android-kernel-observation}

An Android system trace can correlate an app annotation with a kernel event. Each source still observes a particular layer. A scheduler event identifies a scheduling transition, while the app annotation identifies work the app chose to mark.

## Origin

**Documented.** Linux documents kprobe and uprobe tracing separately. AOSP documents Android's platform eBPF loading model and GKI vendor hooks. The Android kernel telemetry guide describes a particular framework beginning with Android 17 QPR2. It does not establish availability for an earlier device, every app, or every probe type. [LINUX-KPROBE](../references.md#linux-kprobe) · [LINUX-UPROBE](../references.md#linux-uprobe) · [ANDROID-BPF](../references.md#android-bpf) · [ANDROID-GKI-HOOKS](../references.md#android-gki-hooks) · [ANDROID-KERNEL-TELEMETRY](../references.md#android-kernel-telemetry)

## Example

**Observed on a dedicated Android 15 API 35 ARM64 emulator.** The fixture enables ATrace app selection and the `sched` category, then runs a debuggable test app tagged with an independent log. The captured app mark and one `sched_switch` record both identify the same app process or main thread. The app reports the same result before, during and after capture. The fixture uses the supported tracing path for that image. No custom eBPF program, probe, or vendor module was installed. [Experiment record](../experiments.md#android-kernel-observation)

```sh
ANDROID_SERIAL=emulator-5580 sh experiments/android-kernel-observation/run.sh
```

Set `ANDROID_HOME` and `JAVA_HOME` as in the app trace fixture. The script requires an explicitly chosen lab emulator because it starts and stops its tracing session.

### ELF entry and return probes {#android-tracefs-uprobes}

**Observed separately on Android 15 API 35 ARM64.** The userdebug emulator exposes `CONFIG_UPROBES=y` and `CONFIG_UPROBE_EVENTS=y`. The collector uses a root ADB shell in the recorded `su` domain with SELinux enforcing. It creates a private tracefs instance and enables only its own event group there. The dynamic event definitions refer to files created by the fixture. [Experiment record](../experiments.md#android-tracefs-uprobes)

The ELF function symbol has virtual address `0x100798`. The runner finds the executable file-backed `PT_LOAD` segment and calculates `p_offset + (symbol_value - p_vaddr)`. The resulting file offset is `0x798`. The kernel receives the file offset. The trace reports a runtime address from the mapped instance of that file. [LINUX-UPROBE](../references.md#linux-uprobe)

| Invocation | Program result | Probe records |
| --- | --- | --- |
| Target with the events disabled | 6 | None |
| Target with both events enabled | 6 | Entry with input 3, return with result 6 |
| Control function in the same ELF | 13 | None |
| Target in a byte-identical copy with another inode | 6 | None |
| Target after removing both events | 6 | None |

The two records match the PID printed by the enabled target. Upstream Linux v6.6 resolves the file during registration and attaches the probe using its inode and computed file offset. The copy control confirms the importance of file identity in this emulator. A copied binary, a different executable offset, and a disabled event are distinct explanations for a missing record. [LINUX-UPROBE-66-IMPLEMENTATION](../references.md#linux-uprobe-66-implementation)

Use a disposable ARM64 Android 15 userdebug emulator prepared with root ADB, the Android SDK and NDK 29.0.14206865. The runner checks the image and does not request root or change SELinux policy. It disables and removes its named tracefs events, deletes the private trace instance and removes both executables.

```sh
ANDROID_SERIAL=emulator-5580 sh experiments/android-tracefs-uprobes/run.sh
```

### eBPF raw tracepoint and map controls {#android-ebpf-counter}

**Observed on the Android 15 API 35 ARM64 userdebug emulator.** A short eBPF program attaches to the raw `sys_enter` tracepoint and increments one counter for a specific syscall number and the fixture's process ID, stored in the kernel as a thread group ID. It reads the syscall number from the tracepoint's raw arguments and uses the current process identity to discard other tasks' events. The pinned Android common kernel source at the build's reported revision declares the raw arguments as a register-context pointer followed by the syscall number. The fixture never reads the contents of that pointer. [ANDROID-BPF-RAW-SYSCALL](../references.md#android-bpf-raw-syscall) · [Experiment record](../experiments.md#android-ebpf-counter)

| Phase | Independent call or state check | Map value |
| --- | --- | --- |
| Program loaded, before attachment | Owned `gettid` succeeded | 0 |
| Attached, selected call | Owned `gettid` succeeded | 1 |
| Attached, other syscall | Owned `getpid` succeeded | 1 |
| Attached, same syscall in another process | Child executed `gettid` and exited with the expected status | 1 |
| After closing the attachment FD | Owned `gettid` succeeded | 1 |

A regular ADB shell receives `EACCES` creating the map. The same fixture can create the map, load and attach from root ADB in the recorded `su` domain. SELinux reports its global enforcing state and the kernel sysctl for disabling unprivileged BPF is zero. No matching audit record was recovered for the shell call, so the exact decision path remains open. This is a disposable userdebug workflow. Android's documented platform loader has a separate boot-time contract. [ANDROID-BPF](../references.md#android-bpf)

```text
Owned process --> syscall entry --> raw tracepoint --> PID and syscall predicate
                                                         |
                                                 count in private map
                                                         |
                                               authorized user-space reader
```

The map is still readable immediately after closing the attachment FD. The kernel source separately unregisters the raw tracepoint in its link release path. The unchanged recovery count verifies that the selected call stops contributing while the program and map FDs are still open. The runner later closes those FDs, removes the fixture executable and restores non-root ADB. [ANDROID-BPF-RAW-LINK](../references.md#android-bpf-raw-link)

To reproduce, start a disposable API 35 ARM64 userdebug emulator with non-root ADB. The runner builds with NDK 29.0.14206865 and switches the selected guest's ADB daemon only for the privileged case. It creates no pinned BPF objects.

```sh
ANDROID_SERIAL=emulator-5580 sh experiments/android-ebpf-counter/run.sh
```

## Mechanism

```text
App mark ---------> app trace record --------------------+
                                                         +---> collector
Scheduler event --> existing kernel tracepoint ----------+
Kernel hook ------> optional privileged BPF aggregation --+
```

| Source | Observation point | Applicability to verify |
| --- | --- | --- |
| Tracepoint and ftrace | A named event that the kernel exposes | Event availability, collector policy, buffers and configuration |
| Kprobe | Eligible kernel instruction or function boundary | Kernel config, precise symbol and build, probe exclusions |
| Uprobe | Eligible user binary location under kernel mediation | Kernel config and exact image-relative file offset |
| eBPF | Authorized program at a supported attachment point | Kernel support, verifier, loader, program type, policy and map access |
| GKI vendor hook | Platform-defined hook for vendor modules | Matching kernel and module interface and vendor configuration |

An eBPF collector can aggregate data at an attachment point and export a count rather than individual events. Attaching an authorized program requires the applicable Android platform path. Generic Linux instructions do not establish that the shell or an APK on a production phone can attach probes. A vendor hook need not be exported as a tracefs event. [ANDROID-BPF](../references.md#android-bpf) · [ANDROID-GKI-HOOKS](../references.md#android-gki-hooks)

## Detection

```text
[Kernel build + enabled configuration + known fixture action]
                            |
                            v
[Authorized collector] ---> [Kernel event + app event + run identity]
```

A collector can attribute a recorded event to a selected process or thread in the observed interval, subject to identifier and clock consistency. Check that the class of event is enabled, correlate control evidence, and inspect collection gaps. A BPF map needs a defined aggregation interval and key. A raw counter without that identity is weak evidence. A same-process app marker can be influenced by the app, while both the app and kernel trace still depend on the integrity of the operating system.

Kernel symbol drift, event filtering, process identity reuse, inlining, buffer overwrite and lost events can reduce coverage. For a uprobe, verify the mapped file identity and executable file offset. Check the argument register at the observed entry and apply the same ABI when interpreting the return. A matching probe record establishes delivery at that address. Attribution to a particular source-level call still depends on image provenance and execution context. A scheduler transition around a call does not prove which managed or native dispatch path it took. Ordinary app work and instrumentation can produce the same scheduling evidence.

## Lifecycle and limits

Stop the selected trace session, release fixture resources and record disabled status and control behavior. The experiments verify scheduler correlation, ELF entry and return probes, and a raw tracepoint program on one emulator image. Probe behavior in APK-mounted libraries, production-device permissions, other BPF program and attachment types, kprobes, vendor hooks and detector performance remain unverified. Compare with [app trace marks](android-app-trace.md) and [Binder dispatch](android-binder-boundary.md) for application-level semantics.
