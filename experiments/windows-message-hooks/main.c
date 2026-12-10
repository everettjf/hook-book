#define _WIN32_WINNT 0x0600
#include <windows.h>
#include <stdio.h>

enum { SCORE_MESSAGE = WM_APP + 1, CONTROL_MESSAGE = WM_APP + 2 };
static unsigned first_signals;
static unsigned second_signals;
static unsigned removal_order;
static unsigned first_peeks;
static unsigned second_peeks;

static LRESULT CALLBACK first_hook(int code, WPARAM removed, LPARAM message) {
    if (code == HC_ACTION && ((const MSG *)message)->message == SCORE_MESSAGE) {
        if (removed == PM_REMOVE) {
            ++first_signals;
            removal_order = removal_order * 10 + 1;
        } else if (removed == PM_NOREMOVE) {
            ++first_peeks;
        }
    }
    return CallNextHookEx(NULL, code, removed, message);
}

static LRESULT CALLBACK second_hook(int code, WPARAM removed, LPARAM message) {
    if (code == HC_ACTION && ((const MSG *)message)->message == SCORE_MESSAGE) {
        if (removed == PM_REMOVE) {
            ++second_signals;
            removal_order = removal_order * 10 + 2;
        } else if (removed == PM_NOREMOVE) {
            ++second_peeks;
        }
    }
    return CallNextHookEx(NULL, code, removed, message);
}

static BOOL peek_score(DWORD thread) {
    MSG message;
    return PostThreadMessageW(thread, SCORE_MESSAGE, 3, 0) &&
        PeekMessageW(&message, NULL, SCORE_MESSAGE, SCORE_MESSAGE, PM_NOREMOVE) &&
        message.message == SCORE_MESSAGE && message.wParam == 3 &&
        PeekMessageW(&message, NULL, SCORE_MESSAGE, SCORE_MESSAGE, PM_REMOVE) &&
        message.message == SCORE_MESSAGE && message.wParam == 3;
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
    const BOOL retrieved = peek_score(thread) && issue(thread, CONTROL_MESSAGE);
    const BOOL removed_second = UnhookWindowsHookEx(second);
    const BOOL removed_first = UnhookWindowsHookEx(first);
    const BOOL recovered = issue(thread, SCORE_MESSAGE);
    printf("retrieved=%d first=%u second=%u unhooked=%d restored=%d\n",
           retrieved, first_signals, second_signals, removed_first && removed_second, recovered);
    printf("noremove_first=%u noremove_second=%u removal_order=%u\n", first_peeks, second_peeks, removal_order);
    return !retrieved || !removed_first || !removed_second || !recovered ||
        first_signals != 1 || second_signals != 1 ||
        first_peeks != 1 || second_peeks != 1 || removal_order != 21;
}
