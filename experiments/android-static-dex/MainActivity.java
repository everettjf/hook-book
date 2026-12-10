package org.hookbook.dexbuild;

import android.app.Activity;
import android.os.Bundle;
import android.os.Process;
import android.util.Log;

public final class MainActivity extends Activity {
    @Override
    public void onCreate(Bundle state) {
        super.onCreate(state);
        int input = getIntent().getIntExtra("input", 0);
        Log.i(getIntent().getStringExtra("tag"),
                "input=" + input + " score=" + Score.value(input)
                        + " sibling=" + Score.sibling(input) + " pid=" + Process.myPid());
        finish();
    }
}
