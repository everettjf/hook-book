#!/bin/sh
set -eu
fixture=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
BOOK_TRACE_SCHED=1 exec sh "$fixture/../android-app-trace/run.sh"
