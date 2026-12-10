package org.hookbook.redeflab;

import android.app.Activity;
import android.content.pm.ApplicationInfo;
import android.os.Bundle;
import android.os.Debug;
import android.util.Log;
import java.io.BufferedReader;
import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileReader;
import java.io.IOException;
import java.io.InputStream;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicInteger;

public final class MainActivity extends Activity {
    private static final CountDownLatch ENTERED = new CountDownLatch(1);
    private static final CountDownLatch RELEASE = new CountDownLatch(1);

    static {
        System.loadLibrary("bookredef");
    }

    private static native void redefine(Class<?> type, byte[] dex);

    static void reachGate() {
        ENTERED.countDown();
        await(RELEASE);
    }

    private static void await(CountDownLatch latch) {
        try {
            if (!latch.await(10, TimeUnit.SECONDS)) {
                throw new IllegalStateException("Fixture timed out");
            }
        } catch (InterruptedException interrupted) {
            Thread.currentThread().interrupt();
            throw new IllegalStateException(interrupted);
        }
    }

    private byte[] asset(String path) throws IOException {
        try (InputStream stream = getAssets().open(path);
                ByteArrayOutputStream output = new ByteArrayOutputStream()) {
            byte[] chunk = new byte[4096];
            for (int read; (read = stream.read(chunk)) != -1; ) {
                output.write(chunk, 0, read);
            }
            return output.toByteArray();
        }
    }

    private static void check(String tag, String label, int value, int expected) {
        if (value != expected) {
            throw new AssertionError(label + ": expected " + expected + ", got " + value);
        }
        Log.i(tag, label + "=" + value);
    }

    private boolean hasExecutableOatMapping() throws IOException {
        String apkDirectory = new File(getApplicationInfo().sourceDir).getParent();
        String artifact = apkDirectory + "/oat/arm64/base.odex";
        try (BufferedReader maps = new BufferedReader(new FileReader("/proc/self/maps"))) {
            for (String line; (line = maps.readLine()) != null; ) {
                if (line.endsWith(" " + artifact) && line.split("\\s+", 3)[1].charAt(2) == 'x') {
                    return true;
                }
            }
        }
        return false;
    }

    private void exercise(String tag) throws Exception {
        byte[] original = asset("original.dex");
        byte[] replacement = asset("replacement.dex");
        check(tag, "baseline", Score.value(3), 6);
        Class<?> fixtureClass = Score.class;
        ClassLoader fixtureLoader = fixtureClass.getClassLoader();
        Log.i(tag, "base_odex_executable_before_agent=" + hasExecutableOatMapping());
        boolean debuggable = (getApplicationInfo().flags & ApplicationInfo.FLAG_DEBUGGABLE) != 0;
        try {
            Debug.attachJvmtiAgent("libbookredef.so", null, getClassLoader());
        } catch (SecurityException denied) {
            if (debuggable) {
                throw denied;
            }
            Log.i(tag, "agent_attach=denied");
            check(tag, "control_after_denial", Score.value(3), 6);
            Log.i(tag, "complete");
            return;
        }
        if (!debuggable) {
            throw new AssertionError("Non-debuggable control unexpectedly attached an agent");
        }
        AtomicInteger oldFrame = new AtomicInteger(Integer.MIN_VALUE);
        Thread worker = new Thread(() -> oldFrame.set(Score.active(3)), "original-frame");
        worker.start();
        try {
            await(ENTERED);
            redefine(fixtureClass, replacement);
            check(tag, "replacement", Score.value(3), 7);
            check(tag, "sibling", Score.sibling(3), 13);
        } finally {
            RELEASE.countDown();
        }
        worker.join(10000);
        check(tag, "old_frame", oldFrame.get(), 6);
        check(tag, "new_frame", Score.active(3), 7);
        redefine(fixtureClass, original);
        check(tag, "restored", Score.value(3), 6);
        check(tag, "restored_frame", Score.active(3), 6);
        if (Score.class != fixtureClass || Score.class.getClassLoader() != fixtureLoader) {
            throw new AssertionError("Class identity or defining loader changed");
        }
        Log.i(tag, "same_class_and_loader=true");
        Log.i(tag, "complete");
    }

    @Override
    public void onCreate(Bundle state) {
        super.onCreate(state);
        String tag = getIntent().getStringExtra("tag");
        new Thread(() -> {
            try {
                exercise(tag);
            } catch (Exception error) {
                throw new IllegalStateException(error);
            } finally {
                runOnUiThread(this::finish);
            }
        }, "fixture").start();
    }
}
