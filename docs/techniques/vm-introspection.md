# Virtual-machine introspection and guest memory evidence {#vm-introspection}

A virtual machine monitor can observe some guest state from outside the guest. A byte read at a guest physical address is direct evidence about that address at one time. Interpreting the byte as a process, a hook or an executed instruction requires more evidence.

## Origin

**Documented.** Garfinkel and Rosenblum's 2003 Livewire paper describes collecting intrusion-detection evidence from outside a guest and reconstructing guest state from the monitor's view. The QEMU monitor and QMP manuals describe state inspection, VM control and physical memory acquisition. Hardware-assisted virtualization and confidentiality features have separate interfaces and trust models. [VMI-LIVEWIRE](../references.md#vmi-livewire) · [QEMU-MONITOR](../references.md#qemu-monitor) · [QEMU-QMP](../references.md#qemu-qmp)

## Example

**Observed on an isolated QEMU TCG guest.** A test boot image writes to guest physical address `0x7000` and signals a ready marker on a fixture console. The host monitor reads the byte while stopped before starting the guest and again after its ready signal and a host pause. It observes 0, then 42 for the first image or 43 for the second. A separate instruction callback records two executions at the selected store address in instrumented runs. The guest is a synthetic boot image, and the monitor uses a local socket with QEMU software translation. [Experiment record](../experiments.md#qemu-observation)

```sh
python3 experiments/qemu-observation/run.py
```

### Hardware-assisted write exits on Apple silicon {#apple-hypervisor-exits}

**Observed on Apple M6, macOS 27.2.** The host uses Hypervisor.framework to run one arm64 vCPU in a three-instruction guest. The guest loads 42, stores it to an address supplied in a register, and executes a hypercall as a completion marker. The ordinary OS of a guest is absent, and the harness verifies the guest's stage-1 MMU is off. The host keeps separate backing pages for code and data. It observes the data only while the vCPU is stopped. [Experiment record](../experiments.md#apple-hypervisor-exits)

| Phase | Guest data page | Exit | Two watched words |
| --- | --- | --- | --- |
| Baseline | Read and write | Hypercall marker | 42, 0 |
| Store to first word | Read-only | Write permission fault at `0x40004000` | 0, 0 |
| Store to adjacent word | Read-only | Write permission fault at `0x40004008` | 0, 0 |
| Resume the adjacent write at its stopped PC | Read and write | Hypercall marker | 0, 42 |
| Repeat original store | Read and write | Hypercall marker | 42, 0 |

The two faults reported the same store PC with different data addresses. The second fault remained resumable. Restoring guest write permission and entering the vCPU again let that instruction complete before the hypercall. The two fields share one 16 KiB mapping. The permission applies to the page, while the reported address and PC allow attribution to the particular access in this fixture. [APPLE-HYPERVISOR](../references.md#apple-hypervisor) · [APPLE-HYPERVISOR-VCPU](../references.md#apple-hypervisor-vcpu) · [ARM-EXCEPTION-MODEL](../references.md#arm-exception-model)

The runner builds one host program and signs two copies. The copy without the Hypervisor entitlement receives `HV_DENIED` from VM creation. The entitled copy runs the guest, destroys it, and verifies that it can create another VM. Reproduce on Apple silicon with Xcode and `kern.hv_support=1`.

```sh
sh experiments/apple-hypervisor-exits/run.sh
```

## Mechanism

```text
[Expected guest image and address mapping]
                 |
                 v
[Host monitor] --- reads paused guest physical memory ---> [Guest byte]
                                               ^
                                               |
                           [Guest instruction and ready signal]
```

Host-side access typically starts with machine-level memory, register, translation or device evidence. A guest virtual address can require page-table interpretation before reaching guest physical memory. The host mapping is another concern. The fixture's real-mode code and known data address avoid process-level structure reconstruction. An actual Windows or Android kernel observer would need the exact guest build, address-space identity, mapping, structure layout and snapshot context before interpreting a native pointer. [VMI-LIVEWIRE](../references.md#vmi-livewire)

In the Apple silicon fixture, a store to a writable guest mapping completes in the guest. A store to the protected mapping returns control to the vCPU owner at the faulting instruction. The owner can inspect the exit and decide whether to resume. An explicit hypercall is a different exit with its own reason in the architecture syndrome.

```text
Writable page   guest store --> backing memory changes --> HVC --> host
Read-only page  guest store --> data abort -------------> host reads PC and address
Recovery        host permits write --> retry store -----> HVC
```

A hardware-assisted design can use mechanisms such as Intel extended page tables (EPT) and VM exits where the corresponding processor and hypervisor expose them. An EPT permission event concerns translation or access at page granularity under those conditions. It does not identify an application or establish a specific instruction from the address alone. KVM and Apple Hypervisor supply host-specific VM interfaces. A confidential guest can restrict access to private memory. [INTEL-SDM](../references.md#intel-sdm) · [KVM-API](../references.md#kvm-api) · [APPLE-HYPERVISOR](../references.md#apple-hypervisor) · [QEMU-SEV](../references.md#qemu-sev)

The Android Emulator's acceleration mode depends on host, architecture and configuration. The iOS simulator supplies a different execution environment from a virtual machine booting an iOS device image. A host-side observation method validated on one kind of guest does not establish availability on a physical phone. [ANDROID-EMU-ACCEL](../references.md#android-emu-accel) · [iOS device boundaries](../ios-device-boundaries.md)

## Detection

Record the host observer, accelerator, guest and vCPU state, memory format, location and time. Pause or use a documented consistency mechanism when comparing state. A synchronized guest marker and independent host read reduce ambiguity about the fixture. In a multi-vCPU OS, concurrent updates and lifecycle can make manually sampled structures inconsistent. A debugger, integrity service or migration can also explain changes in observed state.

For a permission exit, compare the guest mapping, exception class, write flag, reported address and instruction address with the expected guest build. An expected neighboring write can trigger the same page policy. The control in this fixture separates that signal from any inference about the meaning of the first field. A VMI observer trusts the monitor and the reconstruction logic. It may be separated from the guest, but the evidence still depends on the semantics assigned to guest memory. A mismatched symbol profile or stale map can produce a plausible incorrect interpretation. To establish an actual control-flow diversion, correlate the memory state with independent execution evidence.

## Lifecycle and limits

Use a disposable guest, explicit monitor ownership and a recorded baseline. Close the observation channel and terminate the test VM. The QEMU test pauses one emulated CPU and reads a known byte. The Apple silicon test measures one hardware-assisted vCPU and two words with a known address map. Guest operating systems, Intel EPT behavior, confidential VM access, multi-vCPU consistency and monitoring cost remain open. Compare with [translation and execution observation](dynamic-binary-instrumentation.md).
