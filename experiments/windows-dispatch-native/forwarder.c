#include <windows.h>
#include <stdio.h>
#include <string.h>

typedef int (*score_fn)(int);

__declspec(dllimport) int book_score(int value);
extern score_fn volatile __imp_book_score;

__declspec(noinline) static int local_score(int value) {
    return value + 10;
}

int main(void) {
    const HMODULE facade = GetModuleHandleW(L"facade.dll");
    const HMODULE provider = GetModuleHandleW(L"provider.dll");
    if (!facade || !provider) {
        return 1;
    }

    const FARPROC from_facade = GetProcAddress(facade, "book_score");
    const FARPROC from_provider = GetProcAddress(provider, "book_score");
    const score_fn imported_slot = __imp_book_score;
    FARPROC imported_address;
    _Static_assert(sizeof imported_address == sizeof imported_slot, "Expected matching Win64 function pointers");
    memcpy(&imported_address, &imported_slot, sizeof imported_address);

    MEMORY_BASIC_INFORMATION mapping;
    const int provider_owns_import =
        VirtualQuery((const void *)imported_slot, &mapping, sizeof mapping) == sizeof mapping &&
        mapping.AllocationBase == (const void *)provider;
    const int lookups_agree = from_facade && from_facade == from_provider;
    const int slot_matches = from_provider && imported_address == from_provider;
    volatile int input = 3;
    const int imported = book_score(input);
    const int local = local_score(input);

    printf("facade_loaded=1 provider_loaded=1 lookups_agree=%d slot_matches=%d provider_owns_import=%d\n",
        lookups_agree, slot_matches, provider_owns_import);
    printf("forwarded=%d direct_local=%d\n", imported, local);
    return !(lookups_agree && slot_matches && provider_owns_import && imported == 6 && local == 13);
}
