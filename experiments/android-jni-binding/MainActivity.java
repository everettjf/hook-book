package org.hookbook.jnilab;

import android.app.Activity;
import android.os.Bundle;
import android.os.Process;
import android.util.Log;

public final class MainActivity extends Activity {
    @Override
    public void onCreate(Bundle state) {
        super.onCreate(state);
        boolean registration = getIntent().getBooleanExtra("registration", false);
        String tag = getIntent().getStringExtra("tag");
        if (getIntent().getBooleanExtra("defining_loaders", false)) {
            new DefiningLoaders(this, tag).run();
            finish();
            return;
        }
        System.loadLibrary(registration ? "BookRegister" : "BookName");
        int score = Score.score(3);
        int control = Score.control();
        int paths = Score.pathCounts();
        int loader = Score.loaderContext();
        boolean appLoader = Score.class.getClassLoader() == getClassLoader();
        if (score != (registration ? 7 : 6) || control != 13
                || paths != (registration ? 0x0101 : 0x0100) || loader != 15
                || !appLoader) {
            throw new AssertionError("Unexpected fixture result: score=" + score + " control=" + control
                    + " path_counts=" + paths + " loader_observations=" + loader + " app_loader=" + appLoader);
        }
        Log.i(tag, "score=" + score + " control=" + control
                + " named_calls=" + (paths >> 8) + " wrapper_calls=" + (paths & 255)
                + " uid=" + Process.myUid()
                + " class_loader=" + getClassLoader().getClass().getName());
        Log.i(tag, "java_frame_lookup=app_class native_thread_lookup=app_class_missing"
                + " bootstrap_control=found global_ref_call=13");
        Log.i(tag, "complete");
        finish();
    }
}
