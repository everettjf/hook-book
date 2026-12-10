#include <windows.h>
#include <MinHook.h>
#include <stdio.h>
#include <string.h>

__declspec(dllimport) int book_score(int value);
__declspec(dllimport) int book_control(int value);
__declspec(dllimport) int book_provider_calls(void);

typedef int (*score_fn)(int);

static score_fn original;
static int wrapper_calls;

static int wrapper(int value) {
    ++wrapper_calls;
    return original(value) + 1;
}

static int report(const char *phase, score_fn independent, int expected, int wrappers, int providers) {
    const int imported = book_score(3);
    const int resolved = independent(3);
    const int control = book_control(3);
    const int provider_calls = book_provider_calls();
    printf("%s imported=%d resolved=%d control=%d wrapper_calls=%d provider_calls=%d\n",
        phase, imported, resolved, control, wrapper_calls, provider_calls);
    return imported == expected && resolved == expected && control == 13 &&
        wrapper_calls == wrappers && provider_calls == providers;
}

static int succeeded(const char *operation, MH_STATUS status) {
    if (status != MH_OK) {
        fprintf(stderr, "%s failed: %s\n", operation, MH_StatusToString(status));
    }
    return status == MH_OK;
}

int main(void) {
    const HMODULE provider = GetModuleHandleW(L"bookprovider.dll");
    const FARPROC exported = provider ? GetProcAddress(provider, "book_score") : NULL;
    if (!exported) {
        return 1;
    }
    score_fn resolved;
    _Static_assert(sizeof resolved == sizeof exported, "Expected matching Win64 function pointers");
    memcpy(&resolved, &exported, sizeof resolved);
    void *target = (void *)resolved;
    unsigned char baseline[8], changed[8], restored[8];
    memcpy(baseline, target, sizeof baseline);
    if (!report("baseline", resolved, 6, 0, 2) ||
            !succeeded("initialize", MH_Initialize())) {
        return 2;
    }

    void *trampoline = NULL;
    if (!succeeded("create", MH_CreateHook(target, (void *)wrapper, &trampoline))) {
        MH_Uninitialize();
        return 3;
    }
    original = (score_fn)trampoline;
    if (!succeeded("enable", MH_EnableHook(target))) {
        MH_Uninitialize();
        return 4;
    }
    memcpy(changed, target, sizeof changed);
    const int redirected = report("enabled", resolved, 7, 2, 4);
    if (!succeeded("disable", MH_DisableHook(target))) {
        return 5;
    }
    memcpy(restored, target, sizeof restored);
    const int recovered = report("disabled", resolved, 6, 2, 6);
    const int cleaned = succeeded("uninitialize", MH_Uninitialize());
    const int entry_changed = memcmp(baseline, changed, sizeof baseline) != 0;
    const int entry_restored = memcmp(baseline, restored, sizeof baseline) == 0;
    printf("entry_changed=%d entry_restored=%d\n", entry_changed, entry_restored);
    return !(redirected && recovered && cleaned && entry_changed && entry_restored);
}
