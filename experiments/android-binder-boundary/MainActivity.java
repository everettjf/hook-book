package org.hookbook.binderlab;

import android.app.Activity;
import android.content.ComponentName;
import android.content.Intent;
import android.content.ServiceConnection;
import android.os.Bundle;
import android.os.IBinder;
import android.os.Process;
import android.os.RemoteException;
import android.os.SystemClock;
import android.util.Log;
import java.util.concurrent.FutureTask;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicInteger;

public final class MainActivity extends Activity {
    private String tag;

    @Override
    public void onCreate(Bundle state) {
        super.onCreate(state);
        tag = getIntent().getStringExtra("tag");
        boolean effects = getIntent().getBooleanExtra("effects", false);
        if (effects || getIntent().getBooleanExtra("lifecycle", false)) {
            new BinderLifecycle(this, tag).start(effects);
        } else {
            runCase(ScoreService.class, false);
        }
    }

    private void runCase(Class<? extends ScoreService> service, boolean remote) {
        ServiceConnection connection = new ServiceConnection() {
            @Override
            public void onServiceConnected(ComponentName name, IBinder binder) {
                new Thread(() -> inspect(this, binder, remote), "binder-fixture").start();
            }

            @Override
            public void onServiceDisconnected(ComponentName name) {
                throw new IllegalStateException("Unexpected disconnect: " + name);
            }
        };
        if (!bindService(new Intent(this, service), connection, BIND_AUTO_CREATE)) {
            throw new IllegalStateException("Could not bind " + service.getName());
        }
    }

    private static int[] waitFor(IScore score, int field, int expected) throws RemoteException {
        long deadline = SystemClock.elapsedRealtime() + 5000;
        do {
            int[] state = score.asynchronousState();
            if (state[field] == expected) {
                return state;
            }
            SystemClock.sleep(10);
        } while (SystemClock.elapsedRealtime() < deadline);
        throw new AssertionError("The asynchronous phase did not reach its expected state");
    }

    private void inspectAsync(IScore score, boolean remote, int servicePid) throws Exception {
        final int request = 42;
        AtomicInteger callerTid = new AtomicInteger();
        FutureTask<Void> call = new FutureTask<>(() -> {
            callerTid.set(Process.myTid());
            score.record(request);
            return null;
        });
        new Thread(call, "binder-oneway").start();

        int[] pending = waitFor(score, 0, request);
        boolean returnedBeforeRelease;
        try {
            if (remote) {
                call.get(5, TimeUnit.SECONDS);
            }
            returnedBeforeRelease = call.isDone();
            if (pending[1] != 0 || returnedBeforeRelease != remote ||
                    (callerTid.get() == pending[2]) == remote ||
                    pending[3] != (remote ? 1 : 0) || pending[4] != pending[3]) {
                throw new AssertionError("Unexpected asynchronous scope");
            }
        } finally {
            score.release(request);
        }
        call.get(5, TimeUnit.SECONDS);
        waitFor(score, 1, request);
        Log.i(tag, (remote ? "remote" : "local") + " oneway request=" + request
                + " returnedBeforeRelease=" + returnedBeforeRelease
                + " completedBeforeRelease=false completedAfterRelease=true"
                + " callerTid=" + callerTid.get() + " receiverTid=" + pending[2]
                + " service=" + servicePid + " code=" + IScore.Stub.TRANSACTION_record
                + " stubTransactions=" + pending[3] + " oneWayFlag=" + pending[4]);
    }

    private void inspect(ServiceConnection connection, IBinder binder, boolean remote) {
        try {
            IScore score = IScore.Stub.asInterface(binder);
            int[] before = score.counters();
            int result = score.score(3);
            int control = score.status();
            int[] after = score.counters();
            boolean separateProcess = before[0] != Process.myPid();
            boolean localInterface = binder.queryLocalInterface(binder.getInterfaceDescriptor()) != null;
            int methodCalls = after[1] - before[1];
            int transactions = after[2] - before[2];
            if (before[0] != after[0] || result != 6 || control != 13
                    || separateProcess != remote || localInterface == remote
                    || methodCalls != 1 || transactions != (remote ? 1 : 0)) {
                throw new AssertionError("Unexpected binder dispatch observations");
            }
            Log.i(tag, (remote ? "remote" : "local") + " result=" + result + " control=" + control
                    + " client=" + Process.myPid() + " service=" + after[0]
                    + " localInterface=" + localInterface + " methods=" + methodCalls
                    + " scoreTransactions=" + transactions);
            inspectAsync(score, remote, after[0]);
            runOnUiThread(() -> {
                unbindService(connection);
                if (remote) {
                    Log.i(tag, "complete after unbinding both services");
                    finish();
                } else {
                    runCase(ScoreService.Worker.class, true);
                }
            });
        } catch (Exception failure) {
            throw new IllegalStateException(failure);
        }
    }
}
