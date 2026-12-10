#!/bin/sh
set -eu
fixture=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
cd "$scratch"
sw_vers
uname -m
xcrun clang --version
xcrun lldb --version
xcrun clang -g -O0 "$fixture/main.c" -o owned-fixture
expected='first=7 second=9 control=13'
printf 'Baseline: '
./owned-fixture
xcrun lldb --no-lldbinit --batch \
    -o 'breakpoint set --name book_breakpoint_score' \
    -o run -o 'frame variable value' -o 'breakpoint list 1' \
    -o 'breakpoint disable 1' -o continue \
    -- ./owned-fixture > lldb.txt 2>&1 || {
        tr -d '\r' < lldb.txt | expand -t 4 | sed -e "s|$scratch|<fixture-dir>|g" -e 's/[[:blank:]]*$//'
        exit 1
    }
tr -d '\r' < lldb.txt | expand -t 4 | sed -e "s|$scratch|<fixture-dir>|g" -e 's/[[:blank:]]*$//'
grep -q 'stop reason = breakpoint 1.1' lldb.txt
grep -q '(int) value = 3' lldb.txt
grep -q 'hit count = 1' lldb.txt
grep -Fq "$expected" lldb.txt
grep -q 'exited with status = 0' lldb.txt
printf 'Fresh baseline: '
./owned-fixture
