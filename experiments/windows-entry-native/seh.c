#include "seh.h"
#include <MinHook.h>
#include <stdio.h>
#include <string.h>

__declspec(dllimport) int book_seh_score(int value);
__declspec(dllimport) int book_provider_unwinds(void);

typedef int (*score_fn)(int);

static score_fn original;
static int wrapper_entries;
static int wrapper_unwinds;
static int provider_before_wrapper;
static int expected_provider_unwinds;
static int expected_wrapper_unwinds;
static int filter_saw_pre_unwind;

static int wrapper(int value) {
    ++wrapper_entries;
    int result = 0;
    __try {
        result = original(value) + 1;
    } __finally {
        if (AbnormalTermination()) {
            ++wrapper_unwinds;
            provider_before_wrapper += book_provider_unwinds() == expected_provider_unwinds + 1;
        }
    }
    return result;
}

static int accept_fixture_exception(const EXCEPTION_RECORD *record) {
    if (record->ExceptionCode != BOOK_EXCEPTION_CODE ||
            !(record->ExceptionFlags & EXCEPTION_NONCONTINUABLE) ||
            record->NumberParameters != 1 ||
            record->ExceptionInformation[0] != BOOK_EXCEPTION_PAYLOAD) {
        return EXCEPTION_CONTINUE_SEARCH;
    }
    filter_saw_pre_unwind = book_provider_unwinds() == expected_provider_unwinds &&
        wrapper_unwinds == expected_wrapper_unwinds;
    return EXCEPTION_EXECUTE_HANDLER;
}

static int exercise(const char *phase, int enabled) {
    const int before_entries = wrapper_entries;
    const int before_order = provider_before_wrapper;
    expected_provider_unwinds = book_provider_unwinds();
    expected_wrapper_unwinds = wrapper_unwinds;
    filter_saw_pre_unwind = 0;

    const int normal = book_seh_score(3);
    int caught = 0;
    __try {
        (void)book_seh_score(BOOK_RAISE_INPUT);
    } __except (accept_fixture_exception(GetExceptionInformation()->ExceptionRecord)) {
        caught = GetExceptionCode() == BOOK_EXCEPTION_CODE;
    }

    const int entry_delta = wrapper_entries - before_entries;
    const int provider_delta = book_provider_unwinds() - expected_provider_unwinds;
    const int wrapper_delta = wrapper_unwinds - expected_wrapper_unwinds;
    const int ordered = provider_before_wrapper - before_order;
    printf("%s normal=%d caught=%d filter_before_unwind=%d provider_unwind=%d "
           "wrapper_entries=%d wrapper_unwind=%d provider_before_wrapper=%d\n",
           phase, normal, caught, filter_saw_pre_unwind, provider_delta,
           entry_delta, wrapper_delta, ordered);
    return normal == 6 + enabled && caught && filter_saw_pre_unwind &&
        provider_delta == 1 && entry_delta == 2 * enabled &&
        wrapper_delta == enabled && ordered == enabled;
}

static int succeeded(const char *operation, MH_STATUS status) {
    if (status != MH_OK) {
        fprintf(stderr, "%s failed: %s\n", operation, MH_StatusToString(status));
    }
    return status == MH_OK;
}

int main(void) {
    const HMODULE provider = GetModuleHandleW(L"bookseh.dll");
    const FARPROC exported = provider ? GetProcAddress(provider, "book_seh_score") : NULL;
    if (!exported || !exercise("seh_baseline", 0) ||
            !succeeded("initialize", MH_Initialize())) {
        return 1;
    }

    void *target = (void *)exported;
    unsigned char baseline[8], changed[8], restored[8];
    memcpy(baseline, target, sizeof baseline);
    void *trampoline = NULL;
    if (!succeeded("create", MH_CreateHook(target, (void *)wrapper, &trampoline))) {
        MH_Uninitialize();
        return 2;
    }
    original = (score_fn)trampoline;
    if (!succeeded("enable", MH_EnableHook(target))) {
        MH_Uninitialize();
        return 3;
    }
    memcpy(changed, target, sizeof changed);
    const int redirected = exercise("seh_enabled", 1);
    if (!succeeded("disable", MH_DisableHook(target))) {
        return 4;
    }
    memcpy(restored, target, sizeof restored);
    const int recovered = exercise("seh_disabled", 0);
    const int cleaned = succeeded("uninitialize", MH_Uninitialize());
    const int changed_entry = memcmp(baseline, changed, sizeof baseline) != 0;
    const int restored_entry = memcmp(baseline, restored, sizeof baseline) == 0;
    printf("seh_entry_changed=%d seh_entry_restored=%d\n", changed_entry, restored_entry);
    return !(redirected && recovered && cleaned && changed_entry && restored_entry);
}
