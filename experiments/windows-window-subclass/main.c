#define _WIN32_WINNT 0x0600
#include <windows.h>
#include <commctrl.h>
#include <stdio.h>

enum { SCORE = WM_APP + 1, CONTROL = WM_APP + 2 };
static unsigned base_calls;
static unsigned callback_calls;

static LRESULT CALLBACK base_proc(HWND window, UINT message, WPARAM wparam, LPARAM lparam) {
    if (message == SCORE) {
        ++base_calls;
        return (LRESULT)wparam * 2;
    }
    if (message == CONTROL) {
        return 13;
    }
    return DefWindowProcW(window, message, wparam, lparam);
}

static LRESULT CALLBACK score_subclass(HWND window, UINT message, WPARAM wparam, LPARAM lparam,
                                     UINT_PTR id, DWORD_PTR data) {
    (void)id;
    if (message == SCORE) {
        ++callback_calls;
        return DefSubclassProc(window, message, wparam, lparam) + (LRESULT)data;
    }
    return DefSubclassProc(window, message, wparam, lparam);
}

int main(void) {
    const WCHAR *class_name = L"HookBookOwnedWindow";
    const HINSTANCE instance = GetModuleHandleW(NULL);
    const WNDCLASSW cls = { .lpfnWndProc = base_proc, .hInstance = instance, .lpszClassName = class_name };
    if (!RegisterClassW(&cls)) {
        return 1;
    }
    const HWND target = CreateWindowExW(0, class_name, L"", 0, 0, 0, 0, 0,
                                        HWND_MESSAGE, NULL, instance, NULL);
    const HWND sibling = CreateWindowExW(0, class_name, L"", 0, 0, 0, 0, 0,
                                         HWND_MESSAGE, NULL, instance, NULL);
    if (!target || !sibling) {
        return 2;
    }

    const LRESULT before = SendMessageW(target, SCORE, 3, 0);
    DWORD_PTR data = 0;
    if (!SetWindowSubclass(target, score_subclass, 1, 1)
        || !GetWindowSubclass(target, score_subclass, 1, &data) || data != 1) {
        return 3;
    }
    const LRESULT wrapped = SendMessageW(target, SCORE, 3, 0);
    const LRESULT sibling_result = SendMessageW(sibling, SCORE, 3, 0);
    const LRESULT control = SendMessageW(target, CONTROL, 0, 0);
    if (!RemoveWindowSubclass(target, score_subclass, 1)
        || GetWindowSubclass(target, score_subclass, 1, &data)) {
        return 4;
    }
    const LRESULT restored = SendMessageW(target, SCORE, 3, 0);
    DestroyWindow(sibling);
    DestroyWindow(target);
    UnregisterClassW(class_name, instance);

    printf("baseline=%lld wrapped=%lld sibling=%lld control=%lld restored=%lld base=%u callback=%u\n",
           (long long)before, (long long)wrapped, (long long)sibling_result, (long long)control,
           (long long)restored, base_calls, callback_calls);
    return before != 6 || wrapped != 7 || sibling_result != 6 || control != 13
        || restored != 6 || base_calls != 4 || callback_calls != 1;
}
