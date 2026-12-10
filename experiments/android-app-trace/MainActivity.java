package org.hookbook.tracelab;

import android.app.Activity;
import android.os.Bundle;
import android.os.Trace;
import android.util.Log;

public final class MainActivity extends Activity {
    private static int score(int value) {
        return value * 2;
    }

    @Override
    public void onCreate(Bundle state) {
        super.onCreate(state);
        String tag = getIntent().getStringExtra("tag");
        boolean enabled = Trace.isEnabled();
        Trace.beginSection("HookBookOwnedMarker");
        int result;
        try {
            result = score(3);
        } finally {
            Trace.endSection();
        }
        int control = score(4);
        Log.i(tag, "enabled=" + enabled + " result=" + result + " control=" + control);
        finish();
    }
}
