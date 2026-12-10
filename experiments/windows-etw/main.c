#define _WIN32_WINNT 0x0a00
#include <windows.h>
#include <evntrace.h>
#include <evntcons.h>
#include <evntprov.h>
#include <inttypes.h>
#include <stdio.h>
#include <string.h>
#include <wchar.h>

static const GUID provider = {0xc7412ce1, 0x5b0f, 0x432d, {0xb8, 0xde, 0xfd, 0x30, 0x6b, 0x17, 0xd0, 0x13}};
static const EVENT_DESCRIPTOR event = { 1, 0, 0, TRACE_LEVEL_INFORMATION, 0, 0, 1 };
static unsigned marker_counts[4];
static volatile LONG provider_enables, provider_disables;

static void NTAPI provider_control(LPCGUID source, ULONG control, UCHAR level, ULONGLONG any_keyword,
                                   ULONGLONG all_keywords, PEVENT_FILTER_DESCRIPTOR filter, PVOID state) {
    (void)source;
    (void)level;
    (void)any_keyword;
    (void)all_keywords;
    (void)filter;
    (void)state;
    if (control == EVENT_CONTROL_CODE_ENABLE_PROVIDER) {
        InterlockedIncrement(&provider_enables);
    } else if (control == EVENT_CONTROL_CODE_DISABLE_PROVIDER) {
        InterlockedIncrement(&provider_disables);
    }
}

static ULONG write_marker(REGHANDLE registration, ULONG marker) {
    EVENT_DATA_DESCRIPTOR data;
    EventDataDescCreate(&data, &marker, sizeof marker);
    ULONG status = EventWrite(registration, &event, 1, &data);
    printf("marker=%lu enabled=%d write_status=%lu\n",
        marker, EventEnabled(registration, &event), status);
    return status;
}

static void WINAPI receive_event(EVENT_RECORD *record) {
    ULONG marker;
    if (memcmp(&record->EventHeader.ProviderId, &provider, sizeof provider) ||
            record->EventHeader.EventDescriptor.Id != event.Id ||
            record->UserDataLength != sizeof marker) {
        return;
    }
    memcpy(&marker, record->UserData, sizeof marker);
    if (marker >= 1 && marker <= 3) {
        ++marker_counts[marker];
    }
}

static int collect(wchar_t *filename) {
    EVENT_TRACE_LOGFILEW log = {0};
    log.LogFileName = filename;
    log.ProcessTraceMode = PROCESS_TRACE_MODE_EVENT_RECORD;
    log.EventRecordCallback = receive_event;
    TRACEHANDLE reader = OpenTraceW(&log);
    if (reader == INVALID_PROCESSTRACE_HANDLE) {
        printf("open_trace_status=%lu\n", GetLastError());
        return 7;
    }
    ULONG process = ProcessTrace(&reader, 1, NULL, NULL);
    ULONG closed = CloseTrace(reader);
    printf("process_trace_status=%lu close_trace_status=%lu received=%u,%u,%u\n",
        process, closed, marker_counts[1], marker_counts[2], marker_counts[3]);
    return process || closed || marker_counts[1] != 0 || marker_counts[2] != 1 ||
        marker_counts[3] != 0 ? 8 : 0;
}

static int session(REGHANDLE registration) {
    struct {
        EVENT_TRACE_PROPERTIES properties;
        wchar_t session_name[64];
        wchar_t log_filename[MAX_PATH];
    } trace = {0};

    wchar_t name[64], filename[MAX_PATH];
    if (swprintf(name, ARRAYSIZE(name), L"HookBookOwnedEtw-%lu", GetCurrentProcessId()) < 0) {
        return 2;
    }
    const DWORD length = GetFullPathNameW(L"fixture.etl", ARRAYSIZE(filename), filename, NULL);
    if (!length || length >= ARRAYSIZE(filename) ||
            GetFileAttributesW(filename) != INVALID_FILE_ATTRIBUTES) {
        return 2;
    }
    memcpy(trace.log_filename, filename, (length + 1) * sizeof(filename[0]));

    EVENT_TRACE_PROPERTIES *properties = &trace.properties;
    properties->Wnode.BufferSize = sizeof trace;
    properties->Wnode.Flags = WNODE_FLAG_TRACED_GUID;
    properties->Wnode.ClientContext = 1;
    properties->LogFileMode = EVENT_TRACE_FILE_MODE_SEQUENTIAL;
    properties->LoggerNameOffset = (ULONG)((char *)trace.session_name - (char *)&trace);
    properties->LogFileNameOffset = (ULONG)((char *)trace.log_filename - (char *)&trace);

    TRACEHANDLE handle = 0;
    ULONG started = StartTraceW(&handle, name, properties);
    printf("start_trace_status=%lu trace_handle_set=%d trace_handle=%#" PRIx64 "\n",
        started, handle != 0, (uint64_t)handle);
    if (started || !handle) {
        return 3;
    }

    ULONG enabled = EnableTraceEx2(handle, &provider, EVENT_CONTROL_CODE_ENABLE_PROVIDER,
        TRACE_LEVEL_INFORMATION, 1, 0, 1000, NULL);
    printf("enable_status=%lu\n", enabled);
    ULONG sent = enabled ? enabled : write_marker(registration, 2);
    ULONG disabled = EnableTraceEx2(handle, &provider, EVENT_CONTROL_CODE_DISABLE_PROVIDER, 0, 0, 0, 1000, NULL);
    printf("disable_status=%lu\n", disabled);
    ULONG final_write = disabled ? disabled : write_marker(registration, 3);
    ULONG stopped = ControlTraceW(handle, NULL, properties, EVENT_TRACE_CONTROL_STOP);
    printf("stop_status=%lu lost_events=%lu\n", stopped, properties->EventsLost);
    if (enabled || sent || disabled || final_write || stopped || properties->EventsLost) {
        return 4;
    }
    printf("trace_file_present=%d\n", GetFileAttributesW(filename) != INVALID_FILE_ATTRIBUTES);
    return collect(filename);
}

static int inspect_readable_non_trace(void) {
    wchar_t filename[] = L"readable-control.bin";
    HANDLE file = CreateFileW(filename, GENERIC_WRITE, 0, NULL, CREATE_NEW, FILE_ATTRIBUTE_NORMAL, NULL);
    if (file == INVALID_HANDLE_VALUE) return 9;

    char written = 'x', read = 0;
    DWORD count;
    BOOL wrote = WriteFile(file, &written, 1, &count, NULL) && count == 1;
    BOOL writer_closed = CloseHandle(file);
    file = CreateFileW(filename, GENERIC_READ, FILE_SHARE_READ, NULL, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, NULL);
    BOOL readable = FALSE;
    if (file != INVALID_HANDLE_VALUE) {
        readable = ReadFile(file, &read, 1, &count, NULL) && count == 1 && read == written;
        readable = CloseHandle(file) && readable;
    }
    if (!wrote || !writer_closed || !readable) {
        DeleteFileW(filename);
        return 9;
    }

    EVENT_TRACE_LOGFILEW log = {0};
    log.LogFileName = filename;
    TRACEHANDLE reader = OpenTraceW(&log);
    if (reader == INVALID_PROCESSTRACE_HANDLE) {
        printf("readable_non_etl file_readable=1 open_trace_status=%lu\n", GetLastError());
    } else {
        puts("readable_non_etl file_readable=1 trace_handle_set=1");
        CloseTrace(reader);
    }
    return DeleteFileW(filename) ? 0 : 9;
}

int main(int argc, char *argv[]) {
    const int diagnostic = argc == 2 && !strcmp(argv[1], "--diagnostic");
    if (argc != 1 && !diagnostic) return 2;
    REGHANDLE registration = 0;
    ULONG registered = EventRegister(&provider, provider_control, NULL, &registration);
    printf("register_status=%lu provider_handle_set=%d provider_handle=%#" PRIx64 "\n",
        registered, registration != 0, (uint64_t)registration);
    if (registered) {
        return 1;
    }
    int result = write_marker(registration, 1) ? 5 : session(registration);
    ULONG unregistered = EventUnregister(registration);
    printf("unregister_status=%lu\n", unregistered);
    printf("provider_notifications enabled=%ld disabled=%ld\n",
        InterlockedCompareExchange(&provider_enables, 0, 0), InterlockedCompareExchange(&provider_disables, 0, 0));
    if (diagnostic && inspect_readable_non_trace()) return 9;
    return result ? result : (unregistered ? 6 : 0);
}
