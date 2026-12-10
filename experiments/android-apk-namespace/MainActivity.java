package org.hookbook.namespacelab;

import android.app.Activity;
import android.os.Bundle;
import android.util.Log;

public final class MainActivity extends Activity {
    private static native String observe(long importOffset);

    @Override
    public void onCreate(Bundle state) {
        super.onCreate(state);
        String tag = getIntent().getStringExtra("tag");
        System.loadLibrary("BookNamespaceCaller");
        for (String result : observe(BuildProbe.IMPORT_OFFSET).split("\n")) {
            Log.i(tag, result);
        }
        Log.i(tag, "complete");
        finish();
    }
}
