#!/usr/bin/env python3
"""Build a self-contained boot fixture and observe only that QEMU instance."""

import json
import os
from pathlib import Path
import platform
import re
import shlex
import shutil
import socket
import subprocess
import tempfile
import time


FIXTURE = Path(__file__).resolve().parent
RAM_ADDRESS = 0x7000
HOST_PATH = shutil.which("qemu-system-x86_64")
QEMU = Path(HOST_PATH).resolve() if HOST_PATH else None


def wait_for(predicate, error):
    until = time.monotonic() + 15
    while time.monotonic() < until:
        if predicate():
            return
        time.sleep(0.05)
    raise RuntimeError(error)


def qmp(stream, command, arguments=None):
    request = {"execute": command}
    if arguments is not None:
        request["arguments"] = arguments
    stream.write(json.dumps(request).encode() + b"\n")
    while line := stream.readline():
        response = json.loads(line)
        if "error" in response:
            raise RuntimeError(response["error"])
        if "return" in response:
            return response["return"]
    raise RuntimeError(f"QMP closed while executing {command}")


def guest_run(directory, image, marker, expected, plugin_path=None):
    console = directory / "console"
    qmp_path = directory / "qmp.sock"
    after_path = directory / "after.bin"
    before_path = directory / "before.bin"
    log_path = directory / "trace.log"
    directory.mkdir()
    arguments = [
        str(QEMU), "-machine", "pc", "-accel", "tcg", "-smp", "1",
        "-display", "none", "-serial", "none", "-monitor", "none", "-nic", "none",
        "-drive", f"file={image},format=raw,if=ide,snapshot=on",
        "-debugcon", f"file:{console}", "-S", "-qmp", f"unix:{qmp_path},server=on,wait=off",
    ]
    if plugin_path is not None:
        arguments.extend(["-plugin", str(plugin_path), "-d", "plugin", "-D", str(log_path)])
    guest = subprocess.Popen(arguments)
    try:
        wait_for(qmp_path.is_socket, "QMP socket did not appear")
        with socket.socket(socket.AF_UNIX) as channel:
            channel.settimeout(15)
            channel.connect(str(qmp_path))
            with channel.makefile("rwb", buffering=0) as stream:
                if "QMP" not in json.loads(stream.readline()):
                    raise RuntimeError("Expected a QMP greeting")
                qmp(stream, "qmp_capabilities")
                qmp(stream, "pmemsave", {"val": RAM_ADDRESS, "size": 1, "filename": str(before_path)})
                qmp(stream, "cont")
                wait_for(lambda: console.exists() and console.read_bytes(), "Guest did not signal ready")
                qmp(stream, "stop")
                if qmp(stream, "query-status")["running"]:
                    raise RuntimeError("Guest must be paused before sampling")
                qmp(stream, "pmemsave", {"val": RAM_ADDRESS, "size": 1, "filename": str(after_path)})
                qmp(stream, "quit")
        if guest.wait(timeout=15):
            raise RuntimeError("QEMU exited unsuccessfully")
        if console.read_bytes() != marker or before_path.read_bytes() != b"\0" or after_path.read_bytes() != expected:
            raise RuntimeError("Unexpected guest marker or memory value")
        print(f"{directory.name}: initial={before_path.read_bytes().hex()} "
              f"guest_marker={marker.decode()} final={after_path.read_bytes().hex()}")
        if plugin_path is not None:
            log = log_path.read_text()
            matches = re.findall(r"guest_pc=(0x[0-9a-f]+) translated=(\d+) executed=(\d+)", log)
            observed = {address: (int(translated), int(executed)) for address, translated, executed in matches}
            taken, other = ("0x7c30", "0x7c40") if marker == b"A" else ("0x7c40", "0x7c30")
            if set(observed) != {taken, other} or observed[taken][0] < 1 or observed[taken][1] != 2 or observed[other][1] != 0:
                raise RuntimeError(f"Unexpected instruction evidence: {observed}")
            for address, translated, executed in matches:
                print(f"guest_pc={address} translated={translated} executed={executed}")
    finally:
        if guest.poll() is None:
            guest.kill()
            guest.wait(timeout=15)


def main():
    if QEMU is None:
        raise SystemExit("Install qemu-system-x86_64 with TCG plugin support.")
    include = Path(os.environ.get("QEMU_PLUGIN_INCLUDE", QEMU.parent.parent / "include"))
    objcopy = os.environ.get("LLVM_OBJCOPY", "llvm-objcopy")
    clang = os.environ.get("CLANG", "clang")
    glib_flags = shlex.split(subprocess.check_output(["pkg-config", "--cflags", "glib-2.0"], text=True))
    print(f"Host: {platform.system()} {platform.machine()}")
    print(subprocess.check_output([str(QEMU), "--version"], text=True).splitlines()[0])
    print(subprocess.check_output([clang, "--version"], text=True).splitlines()[0])
    print(subprocess.check_output([objcopy, "--version"], text=True).splitlines()[1])
    with tempfile.TemporaryDirectory(prefix="hookbook-", dir="/tmp") as workspace:
        work = Path(workspace)
        plugin_path = work / "observe.so"
        link_args = ["-bundle", "-undefined", "dynamic_lookup"] if platform.system() == "Darwin" else ["-shared", "-fPIC"]
        subprocess.run([clang, "-std=c11", "-Wall", "-Wextra", "-Werror", *link_args,
                        "-I", str(include), *glib_flags, str(FIXTURE / "observe.c"), "-o", str(plugin_path)], check=True)
        for choice, marker, expected in ((0, b"A", b"\x2a"), (1, b"B", b"\x2b")):
            binary = work / f"boot-{choice}.bin"
            obj = work / f"boot-{choice}.o"
            subprocess.run([clang, "--target=i386-unknown-elf", f"-DBOOK_CHOICE={choice}",
                            "-c", str(FIXTURE / "boot.S"), "-o", str(obj)], check=True)
            subprocess.run([objcopy, "-O", "binary", "-j", ".text", str(obj), str(binary)], check=True)
            if len(binary.read_bytes()) != 512:
                raise RuntimeError("Unexpected boot image size")
            if choice == 0:
                guest_run(work / "uninstrumented", binary, marker, expected)
            guest_run(work / f"instrumented-{choice}", binary, marker, expected, plugin_path)


if __name__ == "__main__":
    main()
