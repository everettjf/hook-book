#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <inttypes.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

extern int book_static_frame(int);
extern int book_registered_frame(int);
extern int book_leaf(int);
extern const unsigned char book_static_frame_after_push[];
extern const unsigned char book_static_frame_body[];
extern const unsigned char book_static_frame_epilog[];
extern const unsigned char book_static_frame_end[];
extern const unsigned char book_registered_frame_body[];
extern const unsigned char book_registered_frame_end[];

static void require(int condition, const char *message) {
    if (!condition) {
        fprintf(stderr, "%s\n", message);
        exit(1);
    }
}

static uintptr_t rva(const void *address, DWORD64 base) {
    return (uintptr_t)address - base;
}

static void check_unwind(const char *phase, DWORD64 pc, DWORD64 base,
                         PRUNTIME_FUNCTION entry, unsigned stack_index, BOOL changed_rbx) {
    const DWORD64 saved_rbx = 0x1122334455667788;
    const DWORD64 return_ip = (DWORD64)(uintptr_t)book_leaf;
    _Alignas(16) DWORD64 stack[8] = {0};
    stack[4] = saved_rbx;
    stack[5] = return_ip;

    CONTEXT context = {0};
    context.ContextFlags = CONTEXT_CONTROL | CONTEXT_INTEGER;
    context.Rip = pc;
    context.Rsp = (DWORD64)(uintptr_t)&stack[stack_index];
    context.Rbx = changed_rbx ? 0xaabbccdd : saved_rbx;
    PVOID handler_data = NULL;
    DWORD64 frame = 0;
    PEXCEPTION_ROUTINE handler = RtlVirtualUnwind(UNW_FLAG_NHANDLER, base, pc, entry, &context,
                                                  &handler_data, &frame, NULL);
    require(!handler && context.Rip == return_ip
            && context.Rsp == (DWORD64)(uintptr_t)&stack[6] && context.Rbx == saved_rbx, phase);
    printf("%s caller_ip=1 caller_sp=1 rbx=1\n", phase);
}

int main(void) {
    int leaf = book_leaf(3);
    int direct = book_static_frame(3);
    int mirror = book_registered_frame(3);
    require(leaf == 6 && direct == 6 && mirror == 6, "ordinary fixture results");
    puts("ordinary calls: leaf=6 static_frame=6 registered_frame=6");

    const DWORD64 static_address = (DWORD64)(uintptr_t)book_static_frame;
    const DWORD64 mirror_address = (DWORD64)(uintptr_t)book_registered_frame;
    DWORD64 base = 0;
    PRUNTIME_FUNCTION entry = RtlLookupFunctionEntry(static_address, &base, NULL);
    require(entry && rva(book_static_frame, base) == entry->BeginAddress
            && rva(book_static_frame_end, base) == entry->EndAddress, "static table range");
    DWORD64 lookup_base = 0;
    require(!RtlLookupFunctionEntry((DWORD64)(uintptr_t)book_leaf, &lookup_base, NULL),
            "leaf should have no table entry");
    puts("static frame table=present leaf table=absent");

    check_unwind("entry", static_address, base, entry, 5, FALSE);
    check_unwind("after_push", (DWORD64)(uintptr_t)book_static_frame_after_push, base, entry, 4, FALSE);
    check_unwind("body", (DWORD64)(uintptr_t)book_static_frame_body, base, entry, 0, TRUE);
    check_unwind("epilog", (DWORD64)(uintptr_t)book_static_frame_epilog, base, entry, 4, TRUE);

    const size_t static_size = (uintptr_t)book_static_frame_end - static_address;
    const size_t mirror_size = (uintptr_t)book_registered_frame_end - mirror_address;
    require(static_size == mirror_size && !memcmp(book_static_frame, book_registered_frame, static_size),
            "frame instructions must match");
    require(!RtlLookupFunctionEntry(mirror_address, &lookup_base, NULL),
            "table must be absent before registration");

    RUNTIME_FUNCTION image_registration = {
        .BeginAddress = (DWORD)rva(book_registered_frame, base),
        .EndAddress = (DWORD)rva(book_registered_frame_end, base),
        .UnwindData = entry->UnwindData,
    };
    require(RtlAddFunctionTable(&image_registration, 1, base), "in-image registration failed");
    PRUNTIME_FUNCTION image_lookup = RtlLookupFunctionEntry(mirror_address, &lookup_base, NULL);
    printf("in_image_gap registration=success lookup=%s\n", image_lookup ? "present" : "absent");
    require(RtlDeleteFunctionTable(&image_registration), "removing in-image table failed");

    const unsigned char *unwind_info = (const unsigned char *)(uintptr_t)(base + entry->UnwindData);
    require(unwind_info[0] == 1 && unwind_info[1] == 5 && unwind_info[2] == 2,
            "expected an unchained version 1 record with two unwind codes");
    const size_t unwind_size = 8;  // Header and two unwind-code slots, with no handler data.
    const size_t unwind_offset = (static_size + 3) & ~(size_t)3;
    unsigned char *sample = VirtualAlloc(NULL, unwind_offset + unwind_size,
                                          MEM_RESERVE | MEM_COMMIT, PAGE_READWRITE);
    require(sample != NULL, "sample allocation failed");
    memcpy(sample, (const void *)static_address, static_size);
    memcpy(sample + unwind_offset, unwind_info, unwind_size);
    DWORD old_protection;
    require(VirtualProtect(sample, unwind_offset + unwind_size, PAGE_READONLY, &old_protection),
            "setting sample read-only failed");
    DWORD64 sample_base = (DWORD64)(uintptr_t)sample;
    DWORD64 sample_pc = sample_base + rva(book_static_frame_body, static_address);
    require(!RtlLookupFunctionEntry(sample_pc, &lookup_base, NULL), "unexpected table before registration");

    RUNTIME_FUNCTION registration = {
        .BeginAddress = 0,
        .EndAddress = (DWORD)static_size,
        .UnwindData = (DWORD)unwind_offset,
    };
    require(RtlAddFunctionTable(&registration, 1, sample_base), "private range registration failed");
    PRUNTIME_FUNCTION registered = RtlLookupFunctionEntry(sample_pc, &lookup_base, NULL);
    require(registered && lookup_base == sample_base
            && registered->BeginAddress == registration.BeginAddress
            && registered->EndAddress == registration.EndAddress
            && registered->UnwindData == registration.UnwindData, "registered private range not found");
    check_unwind("registered_body", sample_pc, sample_base, registered, 0, TRUE);
    require(RtlDeleteFunctionTable(&registration), "removing private table failed");
    require(!RtlLookupFunctionEntry(sample_pc, &lookup_base, NULL), "unexpected table after removal");
    require(VirtualFree(sample, 0, MEM_RELEASE), "sample release failed");
    require(book_registered_frame(3) == 6, "ordinary control after removal");
    puts("private_sample lookup: before=absent registered=present removed=absent read_only=1 restored_result=6");
    return 0;
}
