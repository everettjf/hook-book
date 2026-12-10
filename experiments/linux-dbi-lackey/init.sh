#!/bin/sh
set -eu
export PATH=/bin:/sbin:/usr/bin:/usr/sbin

run() {
    mkdir -p /proc /dev /tmp
    mount -t devtmpfs devtmpfs /dev
    exec </dev/console >/dev/console 2>&1
    mount -t proc proc /proc
    uname -srm
    printf 'Alpine '
    cat /etc/alpine-release
    apk --repositories-file /dev/null add --no-network --no-progress --force-non-repository /lab/valgrind.apk
    valgrind --version
    score=$(cat /lab/score-address)
    sibling=$(cat /lab/sibling-address)

    for path in A B; do
        case "$path" in
            A) expected_output=result=6; expected_score=3; expected_sibling=0 ;;
            B) expected_output=result=8; expected_score=0; expected_sibling=1 ;;
        esac
        baseline=$(/lab/fixture "$path")
        test "$baseline" = "$expected_output"
        observed=$(valgrind --tool=lackey --fnname=book_score --trace-mem=yes \
            --log-file=/tmp/lackey /lab/fixture "$path")
        test "$observed" = "$baseline"
        printf 'path=%s baseline=%s under_valgrind=%s\n' "$path" "$baseline" "$observed"
        grep -E 'Counted .* calls to book_score|Exit code:' /tmp/lackey
        grep -Fq "Counted $expected_score calls to book_score()" /tmp/lackey
        awk -v score="$score" -v sibling="$sibling" \
            -v expected_score="$expected_score" -v expected_sibling="$expected_sibling" '
            $0 ~ /^[[:space:]]*S[[:space:]]/ {
                line = $0; sub(/^[[:space:]]*S[[:space:]]+/, "", line)
                split(line, event, ","); sub(/^0+/, "", event[1])
                if (event[2] == 4 && event[1] == score) { print; score_stores++ }
                if (event[2] == 4 && event[1] == sibling) { print; sibling_stores++ }
            }
            END {
                printf "named_score_stores=%d named_sibling_stores=%d\n", score_stores, sibling_stores
                if (score_stores != expected_score || sibling_stores != expected_sibling) exit 1
            }
        ' /tmp/lackey
    done
    printf 'Application results and selected data stores verified.\n'
}

# Keep failures visible through the already connected VM console.
trap 'poweroff -f' EXIT
run
