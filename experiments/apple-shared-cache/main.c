#include <CoreFoundation/CoreFoundation.h>
#include <dlfcn.h>
#include <errno.h>
#include <mach-o/dyld.h>
#include <mach-o/loader.h>
#include <stdbool.h>
#include <stdio.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

static const char *disk_status(const char *path) {
    struct stat info;
    if (stat(path, &info) == 0) {
        return "present";
    }
    return errno == ENOENT || errno == ENOTDIR ? "absent" : "unavailable";
}

static bool loaded(const char *path) {
    // The single-threaded fixture is the only code opening or closing images here.
    const uint32_t count = _dyld_image_count();
    for (uint32_t index = 0; index < count; ++index) {
        const char *name = _dyld_get_image_name(index);
        if (name && strcmp(path, name) == 0) {
            return true;
        }
    }
    return false;
}

static uint32_t image_platform(const struct mach_header *header) {
    if (header->magic != MH_MAGIC_64) {
        return 0;
    }
    const unsigned char *command = (const unsigned char *)header + sizeof(struct mach_header_64);
    size_t remaining = header->sizeofcmds;
    for (uint32_t index = 0; index < header->ncmds && remaining >= sizeof(struct load_command); ++index) {
        const struct load_command *load = (const struct load_command *)command;
        if (load->cmdsize < sizeof(*load) || load->cmdsize > remaining) {
            break;
        }
        if (load->cmd == LC_BUILD_VERSION && load->cmdsize >= sizeof(struct build_version_command)) {
            return ((const struct build_version_command *)load)->platform;
        }
        command += load->cmdsize;
        remaining -= load->cmdsize;
    }
    return 0;
}

static bool describe(const char *label, const void *address, bool system_image) {
    Dl_info info;
    if (!address || !dladdr(address, &info) || !info.dli_fbase || !info.dli_fname) {
        return false;
    }
    const struct mach_header *header = info.dli_fbase;
    const bool in_cache = _dyld_shared_cache_contains_path(info.dli_fname);
    const bool header_flag = (header->flags & MH_DYLIB_IN_CACHE) != 0;
    const char *basename = strrchr(info.dli_fname, '/');
    printf("%s image=%s platform=%u cache_path=%d cache_header=%d stat=%s\n",
        label, system_image ? info.dli_fname : (basename ? basename + 1 : info.dli_fname),
        image_platform(header), in_cache, header_flag, disk_status(info.dli_fname));
    return in_cache == system_image && (system_image || !header_flag);
}

int main(int argc, char **argv) {
    if (argc != 2) {
        return 1;
    }
    const char *path = argv[1];
    pid_t imported_pid = getpid();
    pid_t (*lookup_pid)(void) = (pid_t (*)(void))dlsym(RTLD_DEFAULT, "getpid");
    if (!describe("system", (const void *)lookup_pid, true) ||
            lookup_pid != getpid || lookup_pid() != imported_pid) {
        return 2;
    }
    puts("import_and_lookup_address_agree=1 return_values_agree=1");

    CFTypeID (*lookup_type)(CFTypeRef) =
        (CFTypeID (*)(CFTypeRef))dlsym(RTLD_DEFAULT, "CFGetTypeID");
    if (!describe("framework", (const void *)lookup_type, true) ||
            lookup_type != CFGetTypeID || lookup_type(kCFBooleanTrue) != CFBooleanGetTypeID()) {
        return 4;
    }

    const bool before = loaded(path);
    void *handle = dlopen(path, RTLD_NOW | RTLD_LOCAL);
    if (!handle) {
        fprintf(stderr, "Loading fixture library failed: %s\n", dlerror());
        return 3;
    }
    int (*score)(int) = (int (*)(int))dlsym(handle, "book_cache_control");
    const bool described = describe("fixture", (const void *)score, false);
    const int result = score ? score(3) : 0;
    const bool during = loaded(path);
    const int closed = dlclose(handle);
    const bool after = loaded(path);
    printf("fixture result=%d loaded_before=%d loaded_during=%d dlclose=%d loaded_after=%d stat_after=%s\n",
        result, before, during, closed, after, disk_status(path));
    return !(described && result == 6 && !before && during && closed == 0 && !after);
}
