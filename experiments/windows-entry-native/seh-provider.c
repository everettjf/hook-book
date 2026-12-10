#include "seh.h"

static int provider_unwinds;

__declspec(dllexport) int book_seh_score(int value) {
    if (value == BOOK_RAISE_INPUT) {
        const ULONG_PTR payload = BOOK_EXCEPTION_PAYLOAD;
        __try {
            RaiseException(BOOK_EXCEPTION_CODE, EXCEPTION_NONCONTINUABLE, 1, &payload);
        } __finally {
            provider_unwinds += AbnormalTermination() != 0;
        }
    }
    return value * 2;
}

__declspec(dllexport) int book_provider_unwinds(void) {
    return provider_unwinds;
}
