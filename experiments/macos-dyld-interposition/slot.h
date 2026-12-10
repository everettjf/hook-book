#pragma once
#include <dlfcn.h>
#include <inttypes.h>
#include <mach-o/getsect.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static bool confirm_binding(const char *phase, const char *observer,
                            const void *observing_function, const char *offset_text,
                            const char *expected_library, const char *expected_symbol) {
    char *end;
    uintptr_t offset = strtoull(offset_text, &end, 16);
    Dl_info owner;
    if (end == offset_text || *end || !dladdr(observing_function, &owner)
            || offset > UINTPTR_MAX - (uintptr_t)owner.dli_fbase) {
        return false;
    }

    const struct mach_header_64 *header = owner.dli_fbase;
    uintptr_t address = (uintptr_t)header + offset;
    unsigned long size;
    const uint8_t *section = getsectiondata(header, "__DATA_CONST", "__got", &size);
    if (!section || address < (uintptr_t)section || address - (uintptr_t)section >= size) {
        section = getsectiondata(header, "__DATA", "__la_symbol_ptr", &size);
    }
    if (!section || size < sizeof(void *) || address < (uintptr_t)section
            || address - (uintptr_t)section > size - sizeof(void *)
            || address % _Alignof(void *)) {
        fprintf(stderr, "%s: slot offset outside owned pointer sections\n", observer);
        return false;
    }

    const void *target = *(const void *const *)address;
    Dl_info destination;
    if (!dladdr(target, &destination)) {
        fprintf(stderr, "%s: no image for slot target\n", observer);
        return false;
    }
    const char *slash = strrchr(destination.dli_fname, '/');
    const char *library = slash ? slash + 1 : destination.dli_fname;
    const char *symbol = destination.dli_sname ? destination.dli_sname : "(unknown)";
    if (strcmp(library, expected_library) || strcmp(symbol, expected_symbol)
            || destination.dli_saddr != target) {
        fprintf(stderr, "%s %s: unexpected slot destination %s %s\n",
                phase, observer, library, symbol);
        return false;
    }
    printf("%s %s slot_offset=%#" PRIxPTR " target_image=%s exact_symbol=%s\n",
           phase, observer, offset, library, symbol);
    return true;
}
