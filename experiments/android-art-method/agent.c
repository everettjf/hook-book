#include <stdatomic.h>
#include <stdlib.h>
#include <jvmti.h>

static jvmtiEnv *tooling;
static _Atomic(jmethodID) target;
static atomic_int count;
static atomic_int normal_exits;
static atomic_int exceptional_exits;
static atomic_int last_normal_return;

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

static void JNICALL on_exit(jvmtiEnv *environment, JNIEnv *jni,
                            jthread thread, jmethodID method,
                            jboolean popped_by_exception, jvalue return_value) {
    (void)environment;
    (void)jni;
    (void)thread;
    if (method != atomic_load(&target)) {
        return;
    }
    if (popped_by_exception) {
        atomic_fetch_add(&exceptional_exits, 1);
    } else {
        atomic_store(&last_normal_return, return_value.i);
        atomic_fetch_add(&normal_exits, 1);
    }
}

JNIEXPORT jint JNICALL Agent_OnAttach(JavaVM *vm, char *options, void *reserved) {
    (void)options;
    (void)reserved;
    if ((*vm)->GetEnv(vm, (void **)&tooling, JVMTI_VERSION_1_2) != JNI_OK) {
        return JNI_ERR;
    }
    jvmtiCapabilities capabilities = {
        .can_generate_method_entry_events = 1,
        .can_generate_method_exit_events = 1
    };
    check((*tooling)->AddCapabilities(tooling, &capabilities));
    jvmtiEventCallbacks callbacks = { .MethodEntry = on_entry, .MethodExit = on_exit };
    check((*tooling)->SetEventCallbacks(tooling, &callbacks, sizeof(callbacks)));
    return JNI_OK;
}

JNIEXPORT void JNICALL Java_org_hookbook_artlab_MainActivity_observe(
        JNIEnv *jni, jclass activity, jclass owner, jthread thread, jboolean enabled) {
    (void)activity;
    if (enabled) {
        jmethodID method = (*jni)->GetStaticMethodID(jni, owner, "score", "(I)I");
        if (!method) {
            abort();
        }
        atomic_store(&target, method);
    }
    check((*tooling)->SetEventNotificationMode(
        tooling, enabled ? JVMTI_ENABLE : JVMTI_DISABLE, JVMTI_EVENT_METHOD_ENTRY, thread));
}

JNIEXPORT jint JNICALL Java_org_hookbook_artlab_MainActivity_events(
        JNIEnv *jni, jclass activity) {
    (void)jni;
    (void)activity;
    return atomic_load(&count);
}


JNIEXPORT void JNICALL Java_org_hookbook_artlab_MainActivity_observeExit(
        JNIEnv *jni, jclass activity, jthread thread, jboolean enabled) {
    (void)jni;
    (void)activity;
    check((*tooling)->SetEventNotificationMode(
        tooling, enabled ? JVMTI_ENABLE : JVMTI_DISABLE, JVMTI_EVENT_METHOD_EXIT, thread));
}

JNIEXPORT jintArray JNICALL Java_org_hookbook_artlab_MainActivity_exitSnapshot(
        JNIEnv *jni, jclass activity) {
    (void)activity;
    jint values[] = {atomic_load(&normal_exits), atomic_load(&exceptional_exits),
                     atomic_load(&last_normal_return)};
    jintArray result = (*jni)->NewIntArray(jni, 3);
    if (result) {
        (*jni)->SetIntArrayRegion(jni, result, 0, 3, values);
    }
    return result;
}
