package org.hookbook.artlab;

import android.app.Activity;
import android.os.Bundle;
import android.os.Debug;
import android.util.Log;

import java.util.Arrays;
import java.util.concurrent.ExecutionException;
import java.util.concurrent.FutureTask;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.TimeoutException;

public final class MainActivity extends Activity {
    private static final IllegalArgumentException FIXTURE_EXCEPTION =
            new IllegalArgumentException("negative fixture input");
    private static String tag;

    static {
        System.loadLibrary("bookagent");
    }

    private static native void observe(Class<?> owner, Thread thread, boolean enabled);
    private static native void observeExit(Thread thread, boolean enabled);
    private static native int[] exitSnapshot();
    private static native int events();

    public static int score(int value) {
        if (value < 0) {
            throw FIXTURE_EXCEPTION;
        }
        return value * 2;
    }

    public static int sibling(int value) {
        return value + 10;
    }

    private static void check(String phase, int result, int expected, int expectedEvents) {
        int count = events();
        if (result != expected || count != expectedEvents) {
            throw new AssertionError(phase + " result=" + result + " events=" + count);
        }
        Log.i(tag, phase + " result=" + result + " events=" + count);
    }

    private static void expectOriginalException(String phase, int expectedEvents) {
        try {
            score(-1);
            throw new AssertionError("negative input returned");
        } catch (IllegalArgumentException thrown) {
            if (thrown != FIXTURE_EXCEPTION) {
                throw new AssertionError("unexpected exception", thrown);
            }
        }
        int count = events();
        if (count != expectedEvents) {
            throw new AssertionError(phase + " entry count=" + count);
        }
        Log.i(tag, phase + " original_exception=true events=" + count);
    }

    private static void checkExit(String phase, int returned, int unwound, int lastReturn) {
        int[] snapshot = exitSnapshot();
        if (!Arrays.equals(snapshot, new int[] {returned, unwound, lastReturn})) {
            throw new AssertionError(phase + " exit snapshot=" + Arrays.toString(snapshot));
        }
        Log.i(tag, phase + " normal_exits=" + snapshot[0] + " exceptional_exits=" + snapshot[1]
                + " last_normal_return=" + snapshot[2]);
    }

    private static int workerScore(int input) {
        FutureTask<Integer> task = new FutureTask<>(() -> score(input));
        Thread worker = new Thread(task, "BookControl");
        worker.start();
        try {
            return task.get(5, TimeUnit.SECONDS);
        } catch (InterruptedException failed) {
            Thread.currentThread().interrupt();
            throw new IllegalStateException(failed);
        } catch (ExecutionException | TimeoutException failed) {
            throw new IllegalStateException(failed);
        }
    }

    private static void checkThreadScopedEvents(int input) {
        Thread selected = Thread.currentThread();
        observe(MainActivity.class, selected, true);
        observeExit(selected, true);
        try {
            check("scoped-normal", score(input), 6, 2);
            checkExit("scoped-normal", 1, 0, 6);
            expectOriginalException("scoped-original-exception", 3);
            checkExit("scoped-exception", 1, 1, 6);
            check("unsubscribed-worker", workerScore(input), 6, 3);
            checkExit("unsubscribed-worker", 1, 1, 6);
        } finally {
            observeExit(selected, false);
            observe(MainActivity.class, selected, false);
        }
        check("scoped-restored", score(input), 6, 3);
        expectOriginalException("scoped-restored", 3);
        checkExit("scoped-restored", 1, 1, 6);
    }

    @Override
    public void onCreate(Bundle state) {
        super.onCreate(state);
        tag = getIntent().getStringExtra("tag");
        int input = getIntent().getIntExtra("input", 3);
        check("baseline", score(input), 6, 0);
        expectOriginalException("baseline", 0);
        try {
            Debug.attachJvmtiAgent("libbookagent.so", null, getClassLoader());
        } catch (SecurityException denied) {
            Log.i(tag, "attachment denied for non-debuggable control");
            finish();
            return;
        } catch (java.io.IOException failed) {
            throw new IllegalStateException(failed);
        }
        observe(MainActivity.class, null, true);
        check("observed-target", score(input), 6, 1);
        check("observed-sibling", sibling(input), 13, 1);
        observe(MainActivity.class, null, false);
        check("event-restored", score(input), 6, 1);
        checkThreadScopedEvents(input);
        Log.i(tag, "complete");
        finish();
    }
}
