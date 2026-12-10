package org.hookbook.jnilab;

import android.app.Activity;
import android.os.Process;
import android.util.Log;
import dalvik.system.InMemoryDexClassLoader;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.lang.reflect.InvocationTargetException;
import java.lang.reflect.Method;
import java.nio.ByteBuffer;

final class DefiningLoaders {
    private final Activity activity;
    private final String tag;

    DefiningLoaders(Activity activity, String tag) {
        this.activity = activity;
        this.tag = tag;
    }

    void run() {
        try {
            inspect();
        } catch (IOException | ReflectiveOperationException failure) {
            throw new IllegalStateException("Defining loader fixture failed", failure);
        }
    }

    private void inspect() throws IOException, ReflectiveOperationException {
        System.loadLibrary("BookName");
        InMemoryDexClassLoader loader = new InMemoryDexClassLoader(
                ByteBuffer.wrap(fixtureDex()), activity.getClassLoader().getParent());
        Class<?> other = Class.forName(Score.class.getName(), true, loader);
        require(other != Score.class && other.getName().equals(Score.class.getName())
                && other.getClassLoader() == loader
                && Score.class.getClassLoader() == activity.getClassLoader(),
                "Expected two distinct class objects for the same name");
        Method score = other.getDeclaredMethod("score", int.class);
        score.setAccessible(true);
        Method control = other.getDeclaredMethod("control");
        control.setAccessible(true);
        require((int) control.invoke(null) == 13 && Score.control() == 13,
                "Both managed controls must return 13");
        Log.i(tag, "same_binary_name=true distinct_classes=true app_definer=PathClassLoader"
                + " second_definer=InMemoryDexClassLoader managed_controls=13,13 uid=" + Process.myUid());

        require(Score.selectFixtureBinding(other, false) == 0, "Initial registration failed");
        checkPair(score, "baseline", 6);
        require(Score.selectFixtureBinding(other, true) == 0, "Wrapper registration failed");
        checkPair(score, "wrapped", 7);
        require(Score.selectFixtureBinding(other, false) == 0, "Baseline restoration failed");
        checkPair(score, "restored", 6);

        require(Score.clearFixtureBinding(other) == 0, "UnregisterNatives failed");
        requireUnresolved(score);
        require(Score.score(3) == 6, "App class did not retain its binding");
        int calls = Score.pathCounts();
        require(calls == 0x0701, "Unexpected original or wrapper counts");
        Log.i(tag, "unregistered app=6 second=UnsatisfiedLinkError named_calls=7 wrapper_calls=1");
        Log.i(tag, "complete");
    }

    private byte[] fixtureDex() throws IOException {
        try (InputStream input = activity.getAssets().open("score.dex");
                ByteArrayOutputStream bytes = new ByteArrayOutputStream()) {
            byte[] chunk = new byte[4096];
            for (int count; (count = input.read(chunk)) != -1; ) {
                bytes.write(chunk, 0, count);
            }
            return bytes.toByteArray();
        }
    }

    private void checkPair(Method other, String phase, int expected)
            throws ReflectiveOperationException {
        int app = Score.score(3);
        int second = (int) other.invoke(null, 3);
        require(app == 6 && second == expected, "Unexpected output in " + phase);
        Log.i(tag, phase + " app=" + app + " second=" + second);
    }

    private static void requireUnresolved(Method score) throws ReflectiveOperationException {
        try {
            score.invoke(null, 3);
        } catch (InvocationTargetException wrapped) {
            if (wrapped.getCause() instanceof UnsatisfiedLinkError) {
                return;
            }
            throw wrapped;
        }
        throw new AssertionError("An unregistered method still resolved");
    }

    private static void require(boolean condition, String message) {
        if (!condition) {
            throw new AssertionError(message);
        }
    }
}
