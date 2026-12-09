#include <stdatomic.h>
#include <stdlib.h>
#include <jvmti.h>

static jvmtiEnv *tooling;
static _Atomic(jmethodID) target;
static atomic_int count;

static void check(jvmtiError result) {
    if (result != JVMTI_ERROR_NONE) {
        abort();
    }
}

static void JNICALL on_entry(jvmtiEnv *environment, JNIEnv *jni,
                             jthread thread, jmethodID method) {
    (void)environment;
    (void)jni;
    (void)thread;
    if (method == atomic_load(&target)) {
        atomic_fetch_add(&count, 1);
    }
}

JNIEXPORT jint JNICALL Agent_OnAttach(JavaVM *vm, char *options, void *reserved) {
    (void)options;
    (void)reserved;
    if ((*vm)->GetEnv(vm, (void **)&tooling, JVMTI_VERSION_1_2) != JNI_OK) {
        return JNI_ERR;
    }
    jvmtiCapabilities capabilities = { .can_generate_method_entry_events = 1 };
    check((*tooling)->AddCapabilities(tooling, &capabilities));
    jvmtiEventCallbacks callbacks = { .MethodEntry = on_entry };
    check((*tooling)->SetEventCallbacks(tooling, &callbacks, sizeof(callbacks)));
    return JNI_OK;
}

JNIEXPORT void JNICALL Java_org_hookbook_artlab_MainActivity_observe(
        JNIEnv *jni, jclass activity, jclass owner, jboolean enabled) {
    (void)activity;
    if (enabled) {
        jmethodID method = (*jni)->GetStaticMethodID(jni, owner, "score", "(I)I");
        if (!method) {
            abort();
        }
        atomic_store(&target, method);
    }
    check((*tooling)->SetEventNotificationMode(
        tooling, enabled ? JVMTI_ENABLE : JVMTI_DISABLE, JVMTI_EVENT_METHOD_ENTRY, NULL));
}

JNIEXPORT jint JNICALL Java_org_hookbook_artlab_MainActivity_events(
        JNIEnv *jni, jclass activity) {
    (void)jni;
    (void)activity;
    return atomic_load(&count);
}
