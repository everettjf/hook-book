#include <dlfcn.h>
#include <inttypes.h>
#include <jni.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

extern int book_namespace_score(int input);

static __attribute__((noinline)) int local_score(int input) {
    return input + 10;
}

static void attempt(const char *path, char *out, size_t size) {
    void *image = dlopen(path, RTLD_NOW | RTLD_LOCAL);
    if (image) {
        snprintf(out, size, "admitted");
        dlclose(image);
    } else {
        const char *error = dlerror();
        snprintf(out, size, "%s", error ? error : "no diagnostic");
    }
}

static bool slot_permissions(const unsigned char *slot, char permissions[5]) {
    FILE *maps = fopen("/proc/self/maps", "r");
    if (!maps) {
        return false;
    }
    bool found = false;
    const uintptr_t address = (uintptr_t)slot;
    char line[512];
    while (fgets(line, sizeof line, maps)) {
        uintptr_t start, end;
        if (sscanf(line, "%" SCNxPTR "-%" SCNxPTR " %4s",
                   &start, &end, permissions) == 3 &&
                start <= address && address < end && end - address >= sizeof(void *)) {
            found = true;
            break;
        }
    }
    fclose(maps);
    return found;
}

JNIEXPORT jstring JNICALL Java_org_hookbook_namespacelab_MainActivity_observe(
        JNIEnv *env, jclass owner, jlong import_offset) {
    (void)owner;
    Dl_info caller, provider;
    if (!dladdr((void *)&local_score, &caller) || import_offset <= 0) {
        return (*env)->NewStringUTF(env, "failed to locate caller image");
    }

    // The Java constant comes from inspection of this exact fixture library.
    const unsigned char *base = caller.dli_fbase;
    const unsigned char *slot = base + import_offset;
    char permissions[5];
    if (!slot_permissions(slot, permissions) || permissions[0] != 'r') {
        return (*env)->NewStringUTF(env, "failed to inspect fixture slot");
    }
    void *slot_value;
    memcpy(&slot_value, slot, sizeof slot_value);
    bool attributed = slot_value && dladdr(slot_value, &provider) && provider.dli_fname;

    void *provider_handle = dlopen("libBookNamespaceProvider.so", RTLD_NOW | RTLD_LOCAL);
    void *lookup = provider_handle ? dlsym(provider_handle, "book_namespace_score") : NULL;
    const bool same = lookup && lookup == slot_value;
    volatile int input = 3;
    const int imported = book_namespace_score(input);
    const int control = local_score(input);
    if (provider_handle) {
        dlclose(provider_handle);
    }

    char public_result[160], private_result[480], missing_result[160], output[1440];
    attempt("liblog.so", public_result, sizeof public_result);
    attempt("/system/lib64/libgui.so", private_result, sizeof private_result);
    attempt("libHookBookNamespaceMissing.so", missing_result, sizeof missing_result);
    snprintf(output, sizeof output,
        "imported=%d control=%d resolved_lookup_matches_slot=%d slot_permissions=%s\n"
        "provider=%s\npublic=%s\nprivate=%s\nmissing=%s",
        imported, control, same, permissions, attributed ? provider.dli_fname : "unknown",
        public_result, private_result, missing_result);
    return (*env)->NewStringUTF(env, output);
}
