#!/bin/sh
set -eu
fixture=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
cp "$fixture/Boundary.csproj" "$fixture/Program.cs" "$scratch/"
cd "$scratch"
uname -sm
dotnet --version
dotnet --list-runtimes | sed 's/ \[.*$//'
dotnet build -c Release --nologo -v quiet
printf 'TieredCompilation=0; disassembly of CallBoundary\n'
DOTNET_TieredCompilation=0 DOTNET_JitDisasmDiffable=1 DOTNET_JitDisasm='Program:CallBoundary' \
    dotnet bin/Release/net10.0/Boundary.dll 3 > observed-jit.txt 2>&1
cat observed-jit.txt
grep -q 'input=3 result=13' observed-jit.txt
grep -q 'Assembly listing for method Program:CallBoundary' observed-jit.txt
grep -Eq '(^|[^0-9])1 single block inlinees' observed-jit.txt
calls=$(grep -Eic '^[[:space:]]+(bl|blr|call|callq)[[:space:]]' observed-jit.txt)
test "$calls" -eq 1
printf 'Observed one surviving call instruction and one single-block inlinee.\n'
