package org.hookbook.ptracelab;

import android.app.Activity;
import android.content.pm.ApplicationInfo;
import android.os.Bundle;
import android.util.Log;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Paths;
import java.io.BufferedReader;
import java.io.File;
import java.io.InputStreamReader;
import java.io.IOException;
import java.util.concurrent.TimeUnit;

public final class ProbeActivity extends Activity {
    @Override
    public void onCreate(Bundle state) {
        super.onCreate(state);
        String tag = getIntent().getStringExtra("tag");
        new Thread(() -> exercise(tag), "ptrace-fixture").start();
    }

    private void exercise(String tag) {
        try {
            boolean debuggable = (getApplicationInfo().flags & ApplicationInfo.FLAG_DEBUGGABLE) != 0;
            String domain = new String(Files.readAllBytes(Paths.get("/proc/self/attr/current")),
                    StandardCharsets.UTF_8).replace("\u0000", "").trim();
            Log.i(tag, "app_debuggable=" + debuggable + " uid=" + android.os.Process.myUid()
                    + " context=" + domain);
            File program = new File(getApplicationInfo().nativeLibraryDir, "libownedprobe.so");
            Process probe = new ProcessBuilder(program.getAbsolutePath(), "--report-context")
                    .redirectErrorStream(true).start();
            try {
                if (!probe.waitFor(25, TimeUnit.SECONDS)) {
                    throw new IllegalStateException("Native fixture timed out");
                }
                try (BufferedReader output = new BufferedReader(
                        new InputStreamReader(probe.getInputStream(), StandardCharsets.UTF_8))) {
                    for (String line; (line = output.readLine()) != null; ) {
                        Log.i(tag, line);
                    }
                }
                Log.i(tag, "native_exit=" + probe.exitValue());
                Log.i(tag, "complete");
            } finally {
                if (probe.isAlive()) {
                    probe.destroyForcibly();
                }
            }
        } catch (IOException | InterruptedException failure) {
            throw new IllegalStateException(failure);
        } finally {
            runOnUiThread(this::finish);
        }
    }
}
