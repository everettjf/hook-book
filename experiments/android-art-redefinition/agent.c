#include <jvmti.h>
#include <stdio.h>

static jvmtiEnv *tooling;

JNIEXPORT jint JNICALL Agent_OnAttach(JavaVM *vm, char *options, void *reserved) {
    (void)options;
    (void)reserved;
    if ((*vm)->GetEnv(vm, (void **)&tooling, JVMTI_VERSION_1_2) != JNI_OK) {
        return JNI_ERR;
    }
    jvmtiCapabilities capabilities = { .can_redefine_classes = 1 };
    return (*tooling)->AddCapabilities(tooling, &capabilities) == JVMTI_ERROR_NONE
        ? JNI_OK : JNI_ERR;
}

JNIEXPORT void JNICALL Java_org_hookbook_redeflab_MainActivity_redefine(
        JNIEnv *jni, jclass activity, jclass owner, jbyteArray dex) {
    (void)activity;
    jbyte *bytes = (*jni)->GetByteArrayElements(jni, dex, NULL);
    if (!bytes) {
        return;
    }
    const jvmtiClassDefinition definition = {
        .klass = owner,
        .class_byte_count = (*jni)->GetArrayLength(jni, dex),
        .class_bytes = (const unsigned char *)bytes,
    };
    jvmtiError status = (*tooling)->RedefineClasses(tooling, 1, &definition);
    (*jni)->ReleaseByteArrayElements(jni, dex, bytes, JNI_ABORT);
    if (status != JVMTI_ERROR_NONE) {
        char message[64];
        snprintf(message, sizeof(message), "RedefineClasses failed: %d", status);
        jclass error = (*jni)->FindClass(jni, "java/lang/IllegalStateException");
        if (error) {
            (*jni)->ThrowNew(jni, error, message);
        }
    }
}
