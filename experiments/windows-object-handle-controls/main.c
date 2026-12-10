#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <winternl.h>
#include <inttypes.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <wchar.h>

typedef NTSTATUS (NTAPI *query_object_fn)(HANDLE, OBJECT_INFORMATION_CLASS, PVOID, ULONG, PULONG);
static const DWORD narrow_access = SYNCHRONIZE | PROCESS_QUERY_LIMITED_INFORMATION;
static const DWORD wide_access = SYNCHRONIZE | PROCESS_QUERY_LIMITED_INFORMATION | PROCESS_SET_INFORMATION;

static void require(bool condition, const char *operation) {
    if (!condition) {
        fprintf(stderr, "%s failed (GetLastError=%lu)\n", operation, GetLastError());
        exit(EXIT_FAILURE);
    }
}

static void check_handle(const char *operation, query_object_fn query,
                         HANDLE handle, DWORD pid, bool expect_set_information) {
    PUBLIC_OBJECT_BASIC_INFORMATION basic = {0};
    ULONG bytes = 0;
    NTSTATUS status = query(handle, ObjectBasicInformation, &basic, sizeof(basic), &bytes);
    require(status >= 0 && bytes >= sizeof(basic), "query object basic information");
    DWORD actual_pid = GetProcessId(handle);
    DWORD wait = WaitForSingleObject(handle, 0);

    // Reapply the priority used when starting this fixture.
    BOOL changed = SetPriorityClass(handle, NORMAL_PRIORITY_CLASS);
    DWORD error = changed ? ERROR_SUCCESS : GetLastError();
    printf("%s granted=%#010lx same_child=%d wait=%lu set_priority=%d error=%lu\n",
           operation, basic.GrantedAccess, actual_pid == pid, wait, changed != FALSE, error);

    require(actual_pid == pid && wait == WAIT_TIMEOUT, operation);
    require((basic.GrantedAccess & narrow_access) == narrow_access, operation);
    require(((basic.GrantedAccess & PROCESS_SET_INFORMATION) != 0) == expect_set_information,
            operation);
    require(expect_set_information ? changed != FALSE : !changed && error == ERROR_ACCESS_DENIED,
            operation);
}

int wmain(int argc, wchar_t *argv[]) {
    if (argc == 3 && !wcscmp(argv[1], L"--child")) {
        wchar_t *end;
        uintptr_t raw = (uintptr_t)wcstoull(argv[2], &end, 16);
        require(raw && !*end, "decode fixture event");
        HANDLE gate = (HANDLE)raw;
        DWORD wait = WaitForSingleObject(gate, 15000);
        CloseHandle(gate);
        return wait == WAIT_OBJECT_0 ? 23 : EXIT_FAILURE;
    }

    require(argc == 1, "unexpected arguments");
    query_object_fn query;
    FARPROC symbol = GetProcAddress(GetModuleHandleW(L"ntdll.dll"), "NtQueryObject");
    require(symbol != NULL, "resolve NtQueryObject");
    query = (query_object_fn)(void (*)(void))symbol;

    SECURITY_ATTRIBUTES inheritable = {sizeof(inheritable), NULL, TRUE};
    HANDLE gate = CreateEventW(&inheritable, TRUE, FALSE, NULL);
    require(gate != NULL, "create fixture event");
    wchar_t image[1024];
    DWORD length = GetModuleFileNameW(NULL, image, sizeof(image) / sizeof(*image));
    require(length && length < sizeof(image) / sizeof(*image), "identify fixture executable");
    wchar_t command[1100];
    int length_written = swprintf(command, sizeof(command) / sizeof(*command), L"\"%ls\" --child %llx",
                                  image, (unsigned long long)(uintptr_t)gate);
    require(length_written >= 0 && (size_t)length_written < sizeof(command) / sizeof(*command),
            "form child command");
    STARTUPINFOW startup = {.cb = sizeof(startup)};
    PROCESS_INFORMATION child;
    require(CreateProcessW(image, command, NULL, NULL, TRUE, NORMAL_PRIORITY_CLASS,
                           NULL, NULL, &startup, &child), "start fixture child");
    CloseHandle(child.hThread);

    HANDLE wide = OpenProcess(wide_access, FALSE, child.dwProcessId);
    HANDLE narrow = OpenProcess(narrow_access, FALSE, child.dwProcessId);
    require(wide && narrow, "open child handles");
    check_handle("open_wide", query, wide, child.dwProcessId, true);
    check_handle("open_narrow", query, narrow, child.dwProcessId, false);

    HANDLE limited_copy, same_copy;
    HANDLE self = GetCurrentProcess();
    require(DuplicateHandle(self, wide, self, &limited_copy, narrow_access, FALSE, 0),
            "duplicate with requested access");
    require(DuplicateHandle(self, wide, self, &same_copy, 0, FALSE, DUPLICATE_SAME_ACCESS),
            "duplicate with same access");
    check_handle("duplicate_narrow", query, limited_copy, child.dwProcessId, false);
    check_handle("duplicate_same", query, same_copy, child.dwProcessId, true);
    check_handle("existing_wide", query, wide, child.dwProcessId, true);

    CloseHandle(limited_copy);
    CloseHandle(same_copy);
    CloseHandle(wide);
    CloseHandle(narrow);
    require(SetEvent(gate), "release fixture child");
    require(WaitForSingleObject(child.hProcess, 10000) == WAIT_OBJECT_0, "wait for fixture child");
    DWORD exit_code = 0;
    require(GetExitCodeProcess(child.hProcess, &exit_code) && exit_code == 23, "check child exit");
    CloseHandle(child.hProcess);
    CloseHandle(gate);
    puts("child_exit=23 handles_closed=1");
    return EXIT_SUCCESS;
}
