package org.hookbook.methodtrace;

import android.app.Activity;
import android.os.Bundle;
import android.os.Debug;
import android.os.Process;
import android.util.Log;

import java.io.File;

public final class MainActivity extends Activity {
    private static final IllegalArgumentException EXPECTED = new IllegalArgumentException("fixture");

    private static int beforeTrace(int value) {
        return value * 2;
    }

    private static int normalReturn(int value) {
        return value * 2;
    }

    private static void exceptionalExit() {
        throw EXPECTED;
    }

    private static boolean catchFixtureException() {
        try {
            exceptionalExit();
            return false;
        } catch (IllegalArgumentException thrown) {
            if (thrown != EXPECTED) {
                throw thrown;
            }
            return true;
        }
    }

    private static int afterTrace(int value) {
        return value * 2;
    }

    @Override
    public void onCreate(Bundle state) {
        super.onCreate(state);
        String tag = getIntent().getStringExtra("tag");
        int input = getIntent().getIntExtra("input", 3);
        int baseline = beforeTrace(input);
        File trace = new File(getFilesDir(), "book-method.trace");
        int observed;
        boolean caught;
        Debug.startMethodTracing(trace.getAbsolutePath(), 2 * 1024 * 1024, 0);
        try {
            observed = normalReturn(input);
            caught = catchFixtureException();
        } finally {
            Debug.stopMethodTracing();
        }
        int restored = afterTrace(input);
        if (baseline != 6 || observed != 6 || !caught || restored != 6 || trace.length() == 0) {
            throw new AssertionError("unexpected fixture results");
        }
        Log.i(tag, "pid=" + Process.myPid() + " baseline=6 observed=6 original_exception=true restored=6");
        finish();
    }
}
