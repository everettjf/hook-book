#define _WIN32_WINNT 0x0600
#include <windows.h>
#include <stdio.h>

#define BOOK_EXCEPTION ((DWORD)0xe0422201)
static unsigned observed;
static unsigned completed;

static LONG CALLBACK continue_fixture(EXCEPTION_POINTERS *exception) {
    if (exception->ExceptionRecord->ExceptionCode == BOOK_EXCEPTION) {
        ++completed;
        return EXCEPTION_CONTINUE_EXECUTION;
    }
    return EXCEPTION_CONTINUE_SEARCH;
}

static LONG CALLBACK observe_fixture(EXCEPTION_POINTERS *exception) {
    if (exception->ExceptionRecord->ExceptionCode == BOOK_EXCEPTION) {
        ++observed;
    }
    return EXCEPTION_CONTINUE_SEARCH;
}

int main(void) {
    PVOID terminal = AddVectoredExceptionHandler(0, continue_fixture);
    if (!terminal) {
        return 1;
    }
    RaiseException(BOOK_EXCEPTION, 0, 0, NULL);
    const unsigned before = observed;
    PVOID observer = AddVectoredExceptionHandler(1, observe_fixture);
    if (!observer) {
        RemoveVectoredExceptionHandler(terminal);
        return 2;
    }
    RaiseException(BOOK_EXCEPTION, 0, 0, NULL);
    const unsigned during = observed;
    if (!RemoveVectoredExceptionHandler(observer)) {
        RemoveVectoredExceptionHandler(terminal);
        return 3;
    }
    RaiseException(BOOK_EXCEPTION, 0, 0, NULL);
    const unsigned after = observed;
    if (!RemoveVectoredExceptionHandler(terminal)) {
        return 4;
    }
    printf("observer=%u,%u,%u completed=%u\n", before, during, after, completed);
    return before != 0 || during != 1 || after != 1 || completed != 3;
}
