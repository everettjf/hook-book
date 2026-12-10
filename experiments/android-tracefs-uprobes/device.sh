#!/system/bin/sh
set -eu
directory=$1
offset=$2
group=$3
root=/sys/kernel/tracing
instance=$root/instances/$group
target=$directory/fixture
twin=$directory/twin
entry_added=false
return_added=false
cleanup() {
    if test -d "$instance"; then
        echo 0 > "$instance/tracing_on" 2>/dev/null || :
        if test -e "$instance/events/$group/enable"; then
            echo 0 > "$instance/events/$group/enable" 2>/dev/null || :
        fi
    fi
    if "$entry_added"; then printf -- '-:%s/book_entry\n' "$group" >> "$root/uprobe_events" || :; fi
    if "$return_added"; then printf -- '-:%s/book_return\n' "$group" >> "$root/uprobe_events" || :; fi
    if test -d "$instance"; then rmdir "$instance" || :; fi
}
test ! -e "$instance"
mkdir "$instance"
trap cleanup EXIT
chmod 700 "$target" "$twin"
cmp "$target" "$twin"
test "$(stat -c %i "$target")" != "$(stat -c %i "$twin")"
printf 'identical_copy=1 separate_inode=1\n'
echo 0 > "$instance/tracing_on"
printf 'p:%s/book_entry %s:%s input=%%x0:s32\n' "$group" "$target" "$offset" >> "$root/uprobe_events"
entry_added=true
printf 'r:%s/book_return %s:%s result=$retval:s32\n' "$group" "$target" "$offset" >> "$root/uprobe_events"
return_added=true
echo 0 > "$instance/events/$group/enable"

trace_begin() {
    : > "$instance/trace"
    echo 1 > "$instance/tracing_on"
}

trace_end() {
    echo 0 > "$instance/tracing_on"
}

trace_begin
before=$("$target" target)
trace_end
printf 'disabled: %s\n' "$before"
printf '%s\n' "$before" | grep -q 'route=target result=6$'
if grep -Eq ': book_(entry|return):' "$instance/trace"; then exit 1; fi

echo 1 > "$instance/events/$group/enable"
trace_begin
selected=$("$target" target)
sibling=$("$target" control)
copy=$("$twin" target)
trace_end
printf 'enabled: %s\nsibling: %s\ncopy: %s\n' "$selected" "$sibling" "$copy"
pid=$(printf '%s\n' "$selected" | sed -n 's/^pid=\([0-9]*\) route=target result=6$/\1/p')
test -n "$pid"
grep -E '^# entries-in-buffer/entries-written: 2/2[[:space:]]' "$instance/trace"
test "$(grep -Ec ': book_(entry|return):' "$instance/trace")" -eq 2
grep -E -- "-$pid[[:space:]].*: book_entry: .* input=3$" "$instance/trace"
grep -E -- "-$pid[[:space:]].*: book_return: .* result=6$" "$instance/trace"
printf 'matched_entry=1 matched_return=1 other_probe_records=0\n'

echo 0 > "$instance/events/$group/enable"
printf -- '-:%s/book_entry\n' "$group" >> "$root/uprobe_events"
entry_added=false
printf -- '-:%s/book_return\n' "$group" >> "$root/uprobe_events"
return_added=false
test ! -e "$instance/events/$group"
trace_begin
restored=$("$target" target)
trace_end
printf 'removed: %s\n' "$restored"
if grep -Eq ': book_(entry|return):' "$instance/trace"; then exit 1; fi
rmdir "$instance"
printf 'disabled_records=0 removed_records=0 probes_deleted=1 instance_removed=1\n'
