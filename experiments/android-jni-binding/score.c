#include <jni.h>
#include <pthread.h>
#include <stdatomic.h>

static atomic_uint named_calls;
static atomic_uint wrapper_calls;

JNIEXPORT jint JNICALL Java_org_hookbook_jnilab_Score_score(
        JNIEnv *env, jclass owner, jint value) {
    (void)env;
    (void)owner;
    atomic_fetch_add(&named_calls, 1);
    return value * 2;
}

JNIEXPORT jint JNICALL Java_org_hookbook_jnilab_Score_pathCounts(JNIEnv *env, jclass owner) {
    (void)env;
    (void)owner;
    return (jint)((atomic_load(&named_calls) << 8) | atomic_load(&wrapper_calls));
}

enum loader_observation {
    CALLER_FOUND_APP_CLASS = 1,
    ATTACHED_THREAD_MISSED_APP_CLASS = 2,
    BOOTSTRAP_CLASS_FOUND = 4,
    GLOBAL_REFERENCE_WORKED = 8
};

struct loader_probe {
    JavaVM *vm;
    jclass owner;
    int observations;
};

static void *inspect_loader(void *argument) {
    struct loader_probe *probe = argument;
    JNIEnv *env = NULL;
    if ((*probe->vm)->AttachCurrentThread(probe->vm, &env, NULL) != JNI_OK) {
        return NULL;
    }

    jclass app = (*env)->FindClass(env, "org/hookbook/jnilab/Score");
    if (app) {
        (*env)->DeleteLocalRef(env, app);
    } else if ((*env)->ExceptionCheck(env)) {
        probe->observations |= ATTACHED_THREAD_MISSED_APP_CLASS;
        (*env)->ExceptionClear(env);
    }
    jclass bootstrap = (*env)->FindClass(env, "java/lang/Object");
    if (bootstrap) {
        probe->observations |= BOOTSTRAP_CLASS_FOUND;
        (*env)->DeleteLocalRef(env, bootstrap);
    } else {
        (*env)->ExceptionClear(env);
    }

    jmethodID control = (*env)->GetStaticMethodID(env, probe->owner, "control", "()I");
    if (control) {
        jint value = (*env)->CallStaticIntMethod(env, probe->owner, control);
        if (!(*env)->ExceptionCheck(env) && value == 13) {
            probe->observations |= GLOBAL_REFERENCE_WORKED;
        }
    }
    if ((*env)->ExceptionCheck(env)) {
        (*env)->ExceptionClear(env);
    }
    if ((*probe->vm)->DetachCurrentThread(probe->vm) != JNI_OK) {
        probe->observations = 0;
    }
    return NULL;
}

JNIEXPORT jint JNICALL Java_org_hookbook_jnilab_Score_loaderContext(JNIEnv *env, jclass owner) {
    jclass app = (*env)->FindClass(env, "org/hookbook/jnilab/Score");
    if (app == NULL) {
        return 0;
    }
    int observations = (*env)->IsSameObject(env, app, owner) ? CALLER_FOUND_APP_CLASS : 0;
    (*env)->DeleteLocalRef(env, app);

    struct loader_probe probe = {0};
    if ((*env)->GetJavaVM(env, &probe.vm) != JNI_OK) {
        return 0;
    }
    probe.owner = (*env)->NewGlobalRef(env, owner);
    if (probe.owner == NULL) {
        return 0;
    }
    pthread_t thread;
    if (pthread_create(&thread, NULL, inspect_loader, &probe) == 0) {
        // This join owns the lifetime of both the stack payload and the global reference.
        if (pthread_join(thread, NULL) != 0) {
            (*env)->FatalError(env, "Could not join JNI loader probe");
        }
        observations |= probe.observations;
    }
    (*env)->DeleteGlobalRef(env, probe.owner);
    return observations;
}

static jint JNICALL registered_score(JNIEnv *env, jclass owner, jint value) {
    atomic_fetch_add(&wrapper_calls, 1);
    return Java_org_hookbook_jnilab_Score_score(env, owner, value) + 1;
}

static jint bind_fixture_score(JNIEnv *env, jclass target, jboolean wrap) {
    const JNINativeMethod methods[] = {
        { "score", "(I)I", (void *)(wrap ? registered_score : Java_org_hookbook_jnilab_Score_score) }
    };
    return (*env)->RegisterNatives(env, target, methods, 1);
}

JNIEXPORT jint JNICALL Java_org_hookbook_jnilab_Score_selectFixtureBinding(
        JNIEnv *env, jclass owner, jclass target, jboolean wrap) {
    return (*env)->IsSameObject(env, owner, target)
        ? JNI_ERR : bind_fixture_score(env, target, wrap);
}

JNIEXPORT jint JNICALL Java_org_hookbook_jnilab_Score_clearFixtureBinding(
        JNIEnv *env, jclass owner, jclass target) {
    return (*env)->IsSameObject(env, owner, target)
        ? JNI_ERR : (*env)->UnregisterNatives(env, target);
}

#ifdef BOOK_REGISTER
JNIEXPORT jint JNICALL JNI_OnLoad(JavaVM *vm, void *reserved) {
    (void)reserved;
    JNIEnv *env = NULL;
    if ((*vm)->GetEnv(vm, (void **)&env, JNI_VERSION_1_6) != JNI_OK) {
        return JNI_ERR;
    }
    jclass owner = (*env)->FindClass(env, "org/hookbook/jnilab/Score");
    if (owner == NULL) {
        return JNI_ERR;
    }
    const jint status = bind_fixture_score(env, owner, JNI_TRUE);
    (*env)->DeleteLocalRef(env, owner);
    return status == JNI_OK ? JNI_VERSION_1_6 : JNI_ERR;
}
#endif
