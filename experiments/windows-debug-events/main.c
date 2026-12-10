#define _WIN32_WINNT 0x0600
#include <windows.h>
#include <stdio.h>
#include <wchar.h>

#define BOOK_EXCEPTION ((DWORD)0xe0422202)
#define WAIT_MILLISECONDS 8000
static unsigned callbacks;

static LONG CALLBACK fixture_handler(EXCEPTION_POINTERS *information) {
    const EXCEPTION_RECORD *record = information->ExceptionRecord;
    if (record->ExceptionCode != BOOK_EXCEPTION || record->NumberParameters != 1 ||
        (record->ExceptionInformation[0] != 1 && record->ExceptionInformation[0] != 2)) {
        return EXCEPTION_CONTINUE_SEARCH;
    }
    ++callbacks;
    return EXCEPTION_CONTINUE_EXECUTION;
}

static int child(int under_debugger) {
    PVOID registration = AddVectoredExceptionHandler(1, fixture_handler);
    if (registration == NULL) {
        return 10;
    }
    ULONG_PTR marker = 1;
    RaiseException(BOOK_EXCEPTION, 0, 1, &marker);
    unsigned after_first = callbacks;
    marker = 2;
    RaiseException(BOOK_EXCEPTION, 0, 1, &marker);
    unsigned after_second = callbacks;
    int removed = RemoveVectoredExceptionHandler(registration) != 0;
    printf("child mode=%s returned=2 callback_counts=%u,%u removed=%d\n",
        under_debugger ? "debug" : "plain", after_first, after_second, removed);
    return after_first != (under_debugger ? 0u : 1u) ||
        after_second != (under_debugger ? 1u : 2u) || !removed ? 11 : 0;
}

static int debug_child(DWORD child_pid, DWORD main_tid) {
    unsigned startup = 0, handled = 0, passed = 0, last_chance = 0;
    ULONGLONG deadline = GetTickCount64() + WAIT_MILLISECONDS;
    for (;;) {
        ULONGLONG now = GetTickCount64();
        DEBUG_EVENT event;
        if (now >= deadline || !WaitForDebugEvent(&event, (DWORD)(deadline - now))) {
            fprintf(stderr, "debug_wait_failed=%lu\n", now >= deadline ? WAIT_TIMEOUT : GetLastError());
            return 0;
        }
        if (event.dwProcessId != child_pid) {
            fprintf(stderr, "unexpected_debug_process\n");
            return 0;
        }

        DWORD disposition = DBG_CONTINUE;
        switch (event.dwDebugEventCode) {
        case CREATE_PROCESS_DEBUG_EVENT:
            if (event.u.CreateProcessInfo.hFile != NULL) {
                CloseHandle(event.u.CreateProcessInfo.hFile);
            }
            break;
        case LOAD_DLL_DEBUG_EVENT:
            if (event.u.LoadDll.hFile != NULL) {
                CloseHandle(event.u.LoadDll.hFile);
            }
            break;
        case EXCEPTION_DEBUG_EVENT: {
            const EXCEPTION_DEBUG_INFO *exception = &event.u.Exception;
            const EXCEPTION_RECORD *record = &exception->ExceptionRecord;
            disposition = DBG_EXCEPTION_NOT_HANDLED;
            if (record->ExceptionCode == EXCEPTION_BREAKPOINT && exception->dwFirstChance && !startup) {
                ++startup;
                disposition = DBG_CONTINUE;
            } else if (record->ExceptionCode == BOOK_EXCEPTION) {
                ULONG_PTR marker = record->NumberParameters == 1 ? record->ExceptionInformation[0] : 0;
                int expected_thread = event.dwThreadId == main_tid;
                if (!exception->dwFirstChance) {
                    ++last_chance;
                } else if (expected_thread && marker == 1 && !handled && !passed) {
                    disposition = DBG_CONTINUE;
                    ++handled;
                } else if (expected_thread && marker == 2 && handled == 1 && !passed) {
                    ++passed;
                }
                printf("debug marker=%llu first_chance=%lu initial_thread=%d disposition=%s\n",
                    (unsigned long long)marker, exception->dwFirstChance, expected_thread,
                    disposition == DBG_CONTINUE ? "DBG_CONTINUE" : "DBG_EXCEPTION_NOT_HANDLED");
                fflush(stdout);
            }
            break;
        }
        default:
            break;
        }

        if (!ContinueDebugEvent(event.dwProcessId, event.dwThreadId, disposition)) {
            fprintf(stderr, "debug_continue_failed=%lu\n", GetLastError());
            return 0;
        }
        if (event.dwDebugEventCode == EXIT_PROCESS_DEBUG_EVENT) {
            DWORD exit_code = event.u.ExitProcess.dwExitCode;
            printf("debug handled=%u passed=%u last_chance=%u exit_event=%lu\n",
                handled, passed, last_chance, exit_code);
            return startup == 1 && handled == 1 && passed == 1 && last_chance == 0 && exit_code == 0;
        }
    }
}

static int launch(const wchar_t *image, int debug) {
    wchar_t command[MAX_PATH + 32];
    if (swprintf(command, ARRAYSIZE(command), L"\"%ls\" %ls",
            image, debug ? L"debug-child" : L"plain-child") < 0) {
        return 0;
    }

    STARTUPINFOW startup = { .cb = sizeof startup };
    PROCESS_INFORMATION child_process;
    DWORD flags = debug ? DEBUG_ONLY_THIS_PROCESS : 0;
    if (!CreateProcessW(image, command, NULL, NULL, TRUE, flags,
            NULL, NULL, &startup, &child_process)) {
        fprintf(stderr, "create_process_failed=%lu\n", GetLastError());
        return 0;
    }

    int events_ok = !debug || debug_child(child_process.dwProcessId, child_process.dwThreadId);
    DWORD exit_code = 1;
    int signaled = events_ok && WaitForSingleObject(child_process.hProcess, WAIT_MILLISECONDS) == WAIT_OBJECT_0;
    int exited = signaled && GetExitCodeProcess(child_process.hProcess, &exit_code);
    if (!signaled) {
        TerminateProcess(child_process.hProcess, 12);
    }
    CloseHandle(child_process.hThread);
    CloseHandle(child_process.hProcess);
    printf("parent mode=%s process_signaled=%d child_exit=%lu\n",
        debug ? "debug" : "plain", signaled, exit_code);
    return exited && exit_code == 0;
}

int wmain(int argc, wchar_t **argv) {
    if (argc == 2 && wcscmp(argv[1], L"plain-child") == 0) {
        return child(0);
    }
    if (argc == 2 && wcscmp(argv[1], L"debug-child") == 0) {
        return child(1);
    }
    wchar_t image[MAX_PATH];
    DWORD length = GetModuleFileNameW(NULL, image, ARRAYSIZE(image));
    if (argc != 1 || length == 0 || length >= ARRAYSIZE(image)) {
        return 1;
    }
    setvbuf(stdout, NULL, _IONBF, 0);
    return !(launch(image, 0) && launch(image, 1) && launch(image, 0));
}
