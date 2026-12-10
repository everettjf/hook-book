#include <dlfcn.h>
#include <errno.h>
#include <mach-o/getsect.h>
#include <mach-o/loader.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

extern const struct mach_header_64 _mh_execute_header;
extern int book_provider_score(int value);
extern int book_provider_calls(void);
extern int book_peer_score(int value);

typedef int (*score_fn)(int);

static score_fn original;
static int wrapper_calls;

static int wrapper(int value) {
    ++wrapper_calls;
    return original(value) + 1;
}

static const char *destination(score_fn entry) {
    Dl_info info;
    if (!dladdr((const void *)entry, &info)) {
        return "unknown";
    }
    if (info.dli_fbase == (const void *)&_mh_execute_header) {
        return entry == wrapper ? "wrapper" : "caller";
    }
    if (info.dli_saddr == (const void *)entry && info.dli_sname &&
            strcmp(info.dli_sname, "book_provider_score") == 0) {
        return "provider";
    }
    return "other";
}

int main(int argc, char **argv) {
    if (argc != 3 ||
            (strcmp(argv[1], "classic") != 0 && strcmp(argv[1], "chained") != 0)) {
        return 1;
    }
    const bool classic = strcmp(argv[1], "classic") == 0;
    unsigned long section_size;
    uint8_t *section = getsectiondata(&_mh_execute_header,
        classic ? "__DATA" : "__DATA_CONST",
        classic ? "__la_symbol_ptr" : "__got", &section_size);
    if (!section || section_size < sizeof(score_fn)) {
        return 2;
    }
    // The runner supplies the offset of the fixture's score import within this section.
    char *end;
    errno = 0;
    unsigned long offset = strtoul(argv[2], &end, 10);
    if (errno || end == argv[2] || *end || offset % _Alignof(score_fn) ||
            offset > section_size - sizeof(score_fn)) {
        return 3;
    }
    score_fn volatile *slot = (score_fn volatile *)(section + offset);

    printf("before=%s\n", destination(*slot));
    int baseline = book_provider_score(3);
    original = *slot;
    printf("baseline=%d bound=%s provider_calls=%d\n",
        baseline, destination(original), book_provider_calls());
    if (baseline != 6 || strcmp(destination(original), "provider") || book_provider_calls() != 1) {
        return 4;
    }
    if (!classic) {
        return 0;
    }

    *slot = wrapper;
    int changed = book_provider_score(3);
    int peer = book_peer_score(3);
    printf("changed=%d slot=%s peer=%d wrapper_calls=%d provider_calls=%d\n",
        changed, destination(*slot), peer, wrapper_calls, book_provider_calls());
    const bool selected = *slot == wrapper;
    *slot = original;
    int restored = book_provider_score(3);
    printf("restored=%d slot=%s wrapper_calls=%d provider_calls=%d\n",
        restored, destination(*slot), wrapper_calls, book_provider_calls());
    return changed != 7 || !selected || peer != 6 || restored != 6 ||
        *slot != original || wrapper_calls != 1 || book_provider_calls() != 4;
}
