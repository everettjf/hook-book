# Android native ptrace signal stops {#android-ptrace-signals}

A native tracer can observe a signal-delivery stop and decide whether the tracee receives that signal on continuation. A stop record, an in-process handler call and a live tracer relationship each answer a different question.

## Origin

The Linux `ptrace(2)` manual documents stops, requests and continuation semantics. Android's pinned bionic source shows its libc wrapper issuing the kernel operation. Linux documents `TracerPid` as a process status field. AOSP documents the Android SELinux layer separately. Those records explain the interface, observation and policy layers. The experiment tests a specific Android build and execution domain. [LINUX-PTRACE](../references.md#linux-ptrace) · [ANDROID-BIONIC-PTRACE](../references.md#android-bionic-ptrace) · [LINUX-PROC-STATUS](../references.md#linux-proc-status) · [ANDROID-SELINUX](../references.md#android-selinux)

## Example

**Observed on an ARM64 Android 15 API 35 emulator.** A shell-launched NDK executable forks each of its three test children. Each child installs a `SIGUSR1` handler and raises that signal three times. Only the middle child requests tracing by its own parent with `PTRACE_TRACEME`. The parent checks each expected stop using `waitpid` and `PTRACE_GETSIGINFO`.

| Phase | First `SIGUSR1` | Second `SIGUSR1` | Third `SIGUSR1` | Cumulative counts |
| --- | --- | --- | --- | --- |
| Plain baseline | Handler | Handler | Handler | 1, 2, 3 |
| Traced child | Suppressed at signal-delivery stop | Delivered after tracer continuation | Handler runs after detach | 0, 1, 2 |
| Fresh plain child | Handler | Handler | Handler | 1, 2, 3 |

The traced child reports its parent in `TracerPid` before the selected signals and no tracer after detach. The parent verifies child exit and the runner removes the temporary device directory. The measured SELinux context was `u:r:shell:s0`, in enforcing mode, as UID 2000. The following comparison exercises the owned-child sequence from an app-launched executable. [Raw output and versions](../experiments.md#android-ptrace-signals)

```sh
ANDROID_SERIAL="$EMULATOR_SERIAL" sh experiments/android-ptrace-signals/run.sh
```

Set `ANDROID_HOME` to the SDK containing the named NDK and select an owned API 35 ARM64 emulator.

### APK launch context and signal masks {#app-domain-control}

**Observed on the same Android 15 API 35 arm64 emulator.** A signed APK starts the same native test binary as an executable from its installed package directory. The test binary then forks only its own children. The two APKs differ in the declared `android:debuggable` flag and carry byte-identical DEX and native images. In both cases the executable reports the same UID and SELinux context as its launching app, a `PR_GET_DUMPABLE` value of 1, and an inherited mask blocking `SIGUSR1`. The shell-launched control reports UID 2000, the shell domain and an unblocked `SIGUSR1`. [ANDROID-APP-DEBUGGABLE](../references.md#android-app-debuggable) · [Experiment transcript](../experiments.md#android-ptrace-apk)

The preliminary APK run returned zero handler calls in the plain baseline and exited before the traced phase. Linux preserves the signal mask across `execve` and copies it to a forked child. After the fixture explicitly unblocked its own test signal in each child, both APKs completed with `1,2,3` for the plain baselines and `0,1,2` for the traced child. Each verified detach and successful child exit. The app itself kept its original signal mask. [LINUX-SIGNAL](../references.md#linux-signal)

~~~text
Launcher -> native executable with inherited mask
                         |
                         v
                  owned forked child -> unblock selected SIGUSR1
                                            |
                              plain control or traced delivery
~~~

The recorded application flag describes the launching APK. The dumpable value describes the native executable after launch. The observation covers the executable's own cooperating children. Attaching a debugger to the app process itself, arbitrary targets, other sandbox domains and physical devices remain open.

~~~sh
ANDROID_SERIAL="$EMULATOR_SERIAL" sh experiments/android-ptrace-apk/run.sh
~~~

Use the same dedicated emulator and NDK as the shell fixture, plus SDK build tools 35.0.1 and a JDK with Java 8 cross-compilation support.

## Mechanism

```text
Plain    own SIGUSR1 ----------> child handler

Traced   own SIGUSR1 -> signal-delivery stop -> parent decision
                                               |             |
                                      continue with 0   continue with SIGUSR1
                                               |             |
                                           no handler   child handler

Detach  child stop -> parent detaches -> next SIGUSR1 -> child handler
```

The child explicitly requests tracking, then raises a startup `SIGSTOP` so the parent has a known synchronization point. The parent suppresses that stop signal when resuming. At a signal-delivery stop, continuation with zero suppresses the selected signal. Continuation with `SIGUSR1` on the second selected stop preserves delivery of that signal. For the separate detach step the child raises another `SIGSTOP`. The parent detaches from that stop without delivering the stop signal. The fixture makes no changes to registers, memory or executable code. [LINUX-PTRACE](../references.md#linux-ptrace)

In general, a stopped wait status can describe a signal-delivery stop, a group stop, a system-call stop or a ptrace event. Classify the state before interpreting the signal value or acting on it. The fixture checks the expected signal number and its `siginfo_t` in a controlled single-thread child. Thread groups, competing signals and alternate attach models need separate controls. [LINUX-PTRACE](../references.md#linux-ptrace)

## Detection

```text
[Known child and signal sequence] -> [Parent observer: stop, siginfo, resume]
                   |
                   +--------------> [Child observer: handler count, TracerPid]
```

The parent can report the kernel wait and continuation records for its owned child. The child can report its own observed handler calls and sample its proc status. Matching both to independently known raises helps distinguish a suppressed signal from a signal that never occurred. `TracerPid` is a status snapshot. It can show a tracer for the sampled task but gives no record of callbacks that ran, past tracers, authorization or intent. Access to another process's status and trace controls depends on the platform's own permissions. [LINUX-PROC-STATUS](../references.md#linux-proc-status) · [ANDROID-SELINUX](../references.md#android-selinux)

Debuggers and test tools can legitimately account for a tracer or altered signal delivery. Compare the issued signal, thread, stop class, handler and observed response. Compare with [Windows first-chance debug events](windows-debug-events.md) and [Apple Mach exception delivery](macos-mach-exception-delivery.md) for other platforms' distinct stop and continuation contracts.

## Lifecycle and limits

The parent waits with a bounded timeout, detaches from its own stopped child, checks post-detach delivery, and reaps all test children. It cleans up a stalled fixture via its own child PID. There are no timing estimates or claims about general debugger authorization. The [Android runtime coverage gaps](../coverage.md#research-gaps) track device and policy differences.
