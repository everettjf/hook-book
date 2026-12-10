#define _WIN32_WINNT 0x0600
#include <windows.h>
#include <stdio.h>

enum { SCORE_MESSAGE = WM_APP + 1, CONTROL_MESSAGE = WM_APP + 2 };
static unsigned first_signals;
static unsigned second_signals;

static LRESULT CALLBACK first_hook(int code, WPARAM removed, LPARAM message) {
    if (code == HC_ACTION && removed == PM_REMOVE &&
        ((const MSG *)message)->message == SCORE_MESSAGE) {
        ++first_signals;
    }
    return CallNextHookEx(NULL, code, removed, message);
}

static LRESULT CALLBACK second_hook(int code, WPARAM removed, LPARAM message) {
    if (code == HC_ACTION && removed == PM_REMOVE &&
        ((const MSG *)message)->message == SCORE_MESSAGE) {
        ++second_signals;
    }
    return CallNextHookEx(NULL, code, removed, message);
}

static BOOL issue(DWORD thread, UINT id) {
    MSG message;
    return PostThreadMessageW(thread, id, 3, 0) &&
        PeekMessageW(&message, NULL, id, id, PM_REMOVE) &&
        message.message == id && message.wParam == 3;
}

int main(void) {
    MSG unused;
    const DWORD thread = GetCurrentThreadId();
    PeekMessageW(&unused, NULL, 0, 0, PM_NOREMOVE);
    if (!issue(thread, SCORE_MESSAGE)) {
        return 1;
    }
    const HHOOK first = SetWindowsHookExW(WH_GETMESSAGE, first_hook, NULL, thread);
    if (!first) {
        return 2;
    }
    const HHOOK second = SetWindowsHookExW(WH_GETMESSAGE, second_hook, NULL, thread);
    if (!second) {
        UnhookWindowsHookEx(first);
        return 3;
    }
    const BOOL retrieved = issue(thread, SCORE_MESSAGE) && issue(thread, CONTROL_MESSAGE);
    const BOOL removed_second = UnhookWindowsHookEx(second);
    const BOOL removed_first = UnhookWindowsHookEx(first);
    const BOOL recovered = issue(thread, SCORE_MESSAGE);
    printf("retrieved=%d first=%u second=%u unhooked=%d restored=%d\n",
           retrieved, first_signals, second_signals, removed_first && removed_second, recovered);
    return !retrieved || !removed_first || !removed_second || !recovered ||
        first_signals != 1 || second_signals != 1;
}
