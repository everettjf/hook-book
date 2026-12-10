#include <dlfcn.h>
#include <stdbool.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>

static __attribute__((noinline)) int local_score(int value) {
    return value * 2;
}

int main(int argc, char **argv) {
    if (argc != 3) {
        return 1;
    }
    const bool expect_library = strcmp(argv[2], "ordinary") == 0;
    if (!expect_library && strcmp(argv[2], "hardened") != 0) {
        return 2;
    }

    void *system = dlopen("/usr/lib/libSystem.B.dylib", RTLD_NOW | RTLD_LOCAL);
    if (!system) {
        fprintf(stderr, "System library control failed: %s\n", dlerror());
        return 3;
    }
    pid_t (*system_pid)(void) = (pid_t (*)(void))dlsym(system, "getpid");
    const bool system_ok = system_pid && system_pid() == getpid();
    const bool system_closed = dlclose(system) == 0;
    printf("system_library_control=%s\n", system_ok && system_closed ? "admitted" : "failed");

    volatile int input = argc;
    const int before = local_score(input);
    void *plugin = dlopen(argv[1], RTLD_NOW | RTLD_LOCAL);
    bool plugin_ok;
    if (plugin) {
        int (*score)(int) = (int (*)(int))dlsym(plugin, "book_plugin_score");
        const int result = score ? score(input) : 0;
        const bool closed = dlclose(plugin) == 0;
        printf("owned_dylib=admitted plugin_result=%d closed=%d\n", result, closed);
        plugin_ok = expect_library && result == 7 && closed;
    } else {
        const char *reason = dlerror();
        printf("owned_dylib=denied\nloader_diagnostic=%s\n", reason ? reason : "unavailable");
        plugin_ok = !expect_library && reason && strstr(reason, "Team ID") != NULL;
    }
    const int after = local_score(input);
    printf("local_path_before=%d local_path_after=%d\n", before, after);
    return !(system_ok && system_closed && plugin_ok && before == 6 && after == 6);
}
