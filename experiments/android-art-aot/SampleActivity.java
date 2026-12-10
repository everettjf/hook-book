package org.hookbook.artprofile;

import android.app.Activity;
import android.content.pm.ApplicationInfo;
import android.os.Bundle;
import android.os.Process;
import android.os.SystemClock;
import android.util.Log;
import java.lang.reflect.Method;

public final class SampleActivity extends Activity {
    public static int sampleScore(int seed, int rounds) {
        int sum = 0;
        for (int index = 0; index < rounds; index++) {
            sum += (seed ^ index) & 255;
        }
        return sum;
    }

    @Override
    public void onCreate(Bundle state) {
        super.onCreate(state);
        String tag = getIntent().getStringExtra("tag");
        new Thread(() -> exercise(tag), "BookAotWorker").start();
    }

    private void exercise(String tag) {
        try {
            // Reflection keeps the profiled body distinct from the fixture driver.
            Method score = SampleActivity.class.getDeclaredMethod("sampleScore", int.class, int.class);
            boolean debuggable = (getApplicationInfo().flags & ApplicationInfo.FLAG_DEBUGGABLE) != 0;
            if (debuggable) {
                throw new AssertionError("Expected the non-debuggable fixture");
            }
            Log.i(tag, "ready pid=" + Process.myPid() + " tid=" + Process.myTid()
                    + " debuggable=false");
            long deadline = SystemClock.elapsedRealtime() + 9000;
            int invocations = 0;
            do {
                int actual = (int) score.invoke(null, invocations, 65536);
                if (actual != 8355840) {
                    throw new AssertionError("Unexpected sampled calculation: " + actual);
                }
                invocations++;
            } while (SystemClock.elapsedRealtime() < deadline);
            Log.i(tag, "complete score=8355840 exercised=true");
            runOnUiThread(this::finish);
        } catch (ReflectiveOperationException failure) {
            throw new IllegalStateException(failure);
        }
    }
}
