"""Build and compare the pinned upstream CoreCLR ReJIT test in an owned process."""
import argparse
import os
from pathlib import Path
import platform
import subprocess
import sys

REVISION = "60629d14374c56f1cb51819049ad1fa529307f8d"
FIXTURE = Path(__file__).resolve().parent
ACTIVATE = "ReJIT should be triggered after this method..."
REVERT = "Revert should be triggered after this method..."
TARGET = "Hello from profiler rejit method 'InlineeTarget'!"
DIRECT = "Hello from profiler rejit method 'TriggerDirectInlining'!"
CHAIN = "Hello from profiler rejit method 'TriggerInliningChain'!"
ORIGINAL = "Inline.InlineeTarget ("


def run(*command):
    subprocess.run(command, check=True)


def markers(output):
    lines = [line.strip() for line in output.splitlines()]
    return tuple(sum(line.startswith(prefix) for line in lines)
                 for prefix in (TARGET, ORIGINAL, DIRECT, CHAIN))


def run_profilee(root, env, filename):
    result = subprocess.run(
        ["dotnet", str(root / "managed/rejit.dll"), "RunTest"],
        env=env, capture_output=True, text=True, encoding="utf-8", errors="replace",
        timeout=60,
    )
    (root / filename).write_text(result.stdout + result.stderr, encoding="utf-8")
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path, help=f"dotnet/runtime source at {REVISION}")
    parser.add_argument("output", type=Path, help="dedicated directory for binaries and raw output")
    args = parser.parse_args()
    source, output = args.source.resolve(), args.output.resolve()
    if (source / ".git").exists():
        revision = subprocess.check_output(["git", "-C", str(source), "rev-parse", "HEAD"], text=True).strip()
        if revision != REVISION:
            sys.exit(f"Expected upstream {REVISION}, got {revision}.")

    print(f"Host: {platform.platform()} / {platform.machine()}", flush=True)
    run("dotnet", "--version")
    run("dotnet", "--list-runtimes")
    native = output / "native"
    run("cmake", "-S", str(FIXTURE), "-B", str(native), "-DCMAKE_BUILD_TYPE=Release",
        f"-DRUNTIME_SOURCE={source}")
    run("cmake", "--build", str(native), "--config", "Release", "--parallel")
    run("dotnet", "build", str(FIXTURE / "ReJit.csproj"), "-c", "Release",
        "--artifacts-path", str(output / "dotnet-artifacts"), "-o", str(output / "managed"),
        f"-p:RuntimeSource={source}", "--nologo")

    windows = sys.platform == "win32"
    library = native / ("profiler/Release/Profiler.dll" if windows else "profiler/libProfiler.dylib")
    clean = {key: value for key, value in os.environ.items()
             if not key.upper().startswith(("CORECLR_", "DOTNET_", "COMPLUS_"))}
    clean.update(DOTNET_TieredCompilation="0", DOTNET_JitStress="0", DOTNET_JITMinOpts="0",
                 CORECLR_ENABLE_PROFILING="0")
    enabled = dict(clean, CORECLR_ENABLE_PROFILING="1",
                   CORECLR_PROFILER="{66F7A9DF-8858-4A32-9CFF-3AD0787E0186}",
                   CORECLR_PROFILER_PATH=str(library))
    baseline = run_profilee(output, clean, "baseline.txt")
    profiled = run_profilee(output, enabled, "profiled.txt")
    fresh = run_profilee(output, clean, "fresh.txt")

    baseline_exit = 1234 if windows else 1234 % 256
    for name, result in (("baseline", baseline), ("fresh", fresh)):
        counts = markers(result.stdout)
        print(f"{name}: exit={result.returncode} markers={counts}")
        if (result.returncode != baseline_exit or counts != (0, 6, 0, 0)
                or "ReJIT did not update all instances" not in result.stdout):
            sys.exit(f"{name} control failed. See {output}.")

    before, activation, later = profiled.stdout.partition(ACTIVATE)
    transformed, revert, recovered = later.partition(REVERT)
    print(f"profiled: exit={profiled.returncode}")
    print("marker columns: transformed target, original target, direct caller, chain caller")
    for name, phase in (("before", before), ("transformed", transformed), ("after target revert", recovered)):
        print(f"{name}: {markers(phase)}")
    if (not activation or not revert or profiled.returncode != 100
            or "PROFILER TEST PASSES" not in profiled.stdout
            or markers(before) != (0, 3, 0, 0)
            or markers(transformed) != (3, 0, 1, 1)
            or markers(recovered)[:2] != (0, 3)):
        sys.exit(f"Profiled controls failed. See {output}.")


if __name__ == "__main__":
    main()
