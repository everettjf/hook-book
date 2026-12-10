#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>

extern int book_live_outer(int);
extern const unsigned char book_live_frame_resume[];
extern const unsigned char book_live_outer_resume[];

static unsigned capture_count;

static void require(int condition, const char *message) {
    if (!condition) {
        fprintf(stderr, "%s\n", message);
        exit(1);
    }
}

static void unwind_one(CONTEXT *context) {
    DWORD64 base = 0;
    PRUNTIME_FUNCTION entry = RtlLookupFunctionEntry(context->Rip, &base, NULL);
    require(entry != NULL, "live frame lookup failed");

    PVOID handler_data = NULL;
    DWORD64 frame = 0;
    RtlVirtualUnwind(UNW_FLAG_NHANDLER, base, context->Rip, entry, context,
                     &handler_data, &frame, NULL);
}

void book_capture_live(int value, DWORD64 expected_sp, DWORD64 expected_rbx) {
    require(expected_rbx != (DWORD64)value, "live register control must distinguish both frames");
    CONTEXT context;
    RtlCaptureContext(&context);
    ++capture_count;

    unwind_one(&context);
    require(context.Rip == (DWORD64)(uintptr_t)book_live_frame_resume
            && context.Rbx == (DWORD64)value, "capture caller state differs");

    unwind_one(&context);
    require(context.Rip == (DWORD64)(uintptr_t)book_live_outer_resume
            && context.Rsp == expected_sp && context.Rbx == expected_rbx,
            "outer caller state differs");
    puts("live caller reconstruction: frames=2 caller_ip=1 caller_sp=1 rbx=1");
}

int main(void) {
    int result = book_live_outer(3);
    require(result == 6 && capture_count == 1, "normal return or capture count differs");
    puts("live normal return: result=6 captures=1");
    return 0;
}
