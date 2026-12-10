#include <windows.h>
#include <delayimp.h>
#include <stdio.h>

typedef int (*score_fn)(int);

__declspec(dllimport) int book_delay_score(int value);
extern score_fn volatile __imp_book_delay_score;

static const char *destination(score_fn slot) {
    MEMORY_BASIC_INFORMATION info;
    if (VirtualQuery((const void *)slot, &info, sizeof info) != sizeof info) {
        return "unknown";
    }
    if (info.AllocationBase == (void *)GetModuleHandleW(NULL)) {
        return "caller";
    }
    HMODULE provider = GetModuleHandleW(L"bookdelay.dll");
    return provider && info.AllocationBase == (void *)provider ? "provider" : "other";
}

int main(void) {
    const BYTE *base = (const BYTE *)GetModuleHandleW(NULL);
    const IMAGE_DOS_HEADER *dos = (const IMAGE_DOS_HEADER *)base;
    const IMAGE_NT_HEADERS *nt = (const IMAGE_NT_HEADERS *)(base + dos->e_lfanew);
    const IMAGE_DATA_DIRECTORY directory =
        nt->OptionalHeader.DataDirectory[IMAGE_DIRECTORY_ENTRY_DELAY_IMPORT];
    if (!directory.VirtualAddress || directory.Size < sizeof(ImgDelayDescr)) {
        return 1;
    }
    const ImgDelayDescr *descriptor = (const ImgDelayDescr *)(base + directory.VirtualAddress);
    if (descriptor->grAttrs != dlattrRva ||
            base + descriptor->rvaIAT != (const BYTE *)&__imp_book_delay_score) {
        return 2;
    }
    printf("delay_directory_size=%lu unload_iat_present=%d\n",
        (unsigned long)directory.Size, descriptor->rvaUnloadIAT != 0);
    const score_fn initial = __imp_book_delay_score;
    const int before = GetModuleHandleW(L"bookdelay.dll") != NULL;
    printf("before loaded=%d owner=%s\n", before, destination(initial));
    const int first = book_delay_score(3);
    const score_fn resolved = __imp_book_delay_score;
    const int loaded = GetModuleHandleW(L"bookdelay.dll") != NULL;
    const int changed = resolved != initial;
    printf("first=%d loaded=%d owner=%s changed=%d\n",
        first, loaded, destination(resolved), changed);
    const int second = book_delay_score(4);
    const int stable = resolved == __imp_book_delay_score;
    printf("second=%d stable=%d\n", second, stable);

    const int unloaded = __FUnloadDelayLoadedDLL2("bookdelay.dll") != 0;
    const int remains_loaded = GetModuleHandleW(L"bookdelay.dll") != NULL;
    const int restored = __imp_book_delay_score == initial;
    printf("unload_result=%d loaded=%d restored=%d\n", unloaded, remains_loaded, restored);
    const int supports_unload = descriptor->rvaUnloadIAT != 0;
    if (before || first != 6 || !loaded || !changed || second != 8 || !stable ||
            unloaded != supports_unload || remains_loaded == unloaded || restored != unloaded) {
        return 3;
    }
    if (!unloaded) {
        return 0;
    }

    const int third = book_delay_score(5);
    const score_fn rebound = __imp_book_delay_score;
    const int loaded_again = GetModuleHandleW(L"bookdelay.dll") != NULL;
    const int changed_again = rebound != initial;
    printf("third=%d loaded=%d owner=%s changed=%d\n",
        third, loaded_again, destination(rebound), changed_again);

    const int unloaded_again = __FUnloadDelayLoadedDLL2("bookdelay.dll") != 0;
    const int still_loaded = GetModuleHandleW(L"bookdelay.dll") != NULL;
    const int restored_again = __imp_book_delay_score == initial;
    printf("final_unload_result=%d loaded=%d restored=%d\n",
        unloaded_again, still_loaded, restored_again);
    return third != 10 || !loaded_again || !changed_again ||
        !unloaded_again || still_loaded || !restored_again;
}
