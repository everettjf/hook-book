package org.hookbook.artlab;

import android.app.Activity;
import android.os.Bundle;
import android.os.Debug;
import android.util.Log;

public final class MainActivity extends Activity {
    private static String tag;

    static {
        System.loadLibrary("bookagent");
    }

    private static native void observe(Class<?> owner, boolean enabled);
    private static native int events();

    public static int score(int value) {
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

    @Override
    public void onCreate(Bundle state) {
        super.onCreate(state);
        tag = getIntent().getStringExtra("tag");
        int input = getIntent().getIntExtra("input", 3);
        check("baseline", score(input), 6, 0);
        try {
            Debug.attachJvmtiAgent("libbookagent.so", null, getClassLoader());
        } catch (SecurityException denied) {
            Log.i(tag, "attachment denied for non-debuggable control");
            finish();
            return;
        } catch (java.io.IOException failed) {
            throw new IllegalStateException(failed);
        }
        observe(MainActivity.class, true);
        check("observed-target", score(input), 6, 1);
        check("observed-sibling", sibling(input), 13, 1);
        observe(MainActivity.class, false);
        check("event-restored", score(input), 6, 1);
        Log.i(tag, "complete");
        finish();
    }
}
