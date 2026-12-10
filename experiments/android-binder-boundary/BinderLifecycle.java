package org.hookbook.binderlab;

import android.app.Activity;
import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.content.ServiceConnection;
import android.os.DeadObjectException;
import android.os.IBinder;
import android.os.Process;
import android.util.Log;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.LinkedBlockingQueue;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicInteger;

final class BinderLifecycle implements ServiceConnection {
    private final Activity activity;
    private final String tag;
    private final LinkedBlockingQueue<IBinder> connections = new LinkedBlockingQueue<>();
    private final CountDownLatch disconnected = new CountDownLatch(1);

    BinderLifecycle(Activity activity, String tag) {
        this.activity = activity;
        this.tag = tag;
    }

    void start(boolean effects) {
        if (!activity.bindService(new Intent(activity, ScoreService.Worker.class),
                this, Context.BIND_AUTO_CREATE)) {
            throw new AssertionError("Could not bind private worker");
        }
        new Thread(effects ? this::inspectEffects : this::inspect, "binder-lifecycle").start();
    }

    @Override
    public void onServiceConnected(ComponentName name, IBinder binder) {
        connections.add(binder);
    }

    @Override
    public void onServiceDisconnected(ComponentName name) {
        disconnected.countDown();
    }

    private IBinder awaitConnection() throws InterruptedException {
        IBinder binder = connections.poll(10, TimeUnit.SECONDS);
        if (binder == null) {
            throw new AssertionError("Service connection timed out");
        }
        return binder;
    }

    private void inspect() {
        try {
            IBinder original = awaitConnection();
            IScore oldScore = IScore.Stub.asInterface(original);
            int oldPid = oldScore.counters()[0];
            int baseline = oldScore.score(3);
            int baselineStatus = oldScore.status();
            if (oldPid == Process.myPid() || baseline != 6 || baselineStatus != 13
                    || !original.pingBinder()) {
                throw new AssertionError("Remote baseline did not run");
            }

            AtomicInteger removedCalls = new AtomicInteger();
            IBinder.DeathRecipient removed = () -> removedCalls.incrementAndGet();
            CountDownLatch died = new CountDownLatch(1);
            original.linkToDeath(removed, 0);
            original.linkToDeath(died::countDown, 0);
            boolean unlinked = original.unlinkToDeath(removed, 0);
            if (!unlinked || died.getCount() != 1) {
                throw new AssertionError("Death callbacks were not in the expected initial state");
            }
            Log.i(tag, "lifecycle baseline=" + baseline + " control=" + baselineStatus
                    + " client=" + Process.myPid() + " worker=" + oldPid
                    + " removedRegistration=" + unlinked);

            oldScore.stopFixtureWorker();
            if (!died.await(10, TimeUnit.SECONDS) || !disconnected.await(10, TimeUnit.SECONDS)) {
                throw new AssertionError("Death or disconnection callback timed out");
            }
            requireDead(original, oldScore);
            Log.i(tag, "lifecycle deathRecipient=true serviceDisconnected=true"
                    + " originalPing=false originalCall=DeadObjectException");

            IBinder replacement = awaitConnection();
            IScore newScore = IScore.Stub.asInterface(replacement);
            int newPid = newScore.counters()[0];
            int restored = newScore.score(3);
            int restoredStatus = newScore.status();
            requireDead(original, oldScore);
            if (newPid == oldPid || newPid == Process.myPid() || original == replacement
                    || restored != baseline || restoredStatus != baselineStatus
                    || removedCalls.get() != 0) {
                throw new AssertionError("Unexpected replacement or removed-recipient result");
            }
            Log.i(tag, "lifecycle recovered=" + restored + " control=" + restoredStatus
                    + " replacementWorker=" + newPid
                    + " distinctProxy=true staleCall=DeadObjectException removedCalls=" + removedCalls.get());
            activity.runOnUiThread(() -> {
                activity.unbindService(this);
                Log.i(tag, "complete after unbinding replacement service");
                activity.finish();
            });
        } catch (Exception failure) {
            throw new IllegalStateException(failure);
        }
    }

    private void inspectEffects() {
        try {
            IBinder original = awaitConnection();
            IScore score = IScore.Stub.asInterface(original);
            int originalPid = score.counters()[0];
            if (originalPid == Process.myPid() || score.readFixtureEffect(101) != 0
                    || score.readFixtureEffect(102) != 0 || score.readFixtureEffect(103) != 0) {
                throw new AssertionError("The worker and empty baseline were not established");
            }
            int baseline = score.writeFixtureEffect(101, IScore.RETURN_AFTER_WRITE, tag);
            if (baseline != 202 || score.readFixtureEffect(101) != baseline) {
                throw new AssertionError("The known positive write and reply did not agree");
            }
            Log.i(tag, "effects baseline request=101 reply=202 persisted=202 worker=" + originalPid);

            IBinder second = loseReply(original, 102, true);
            IBinder third = loseReply(second, 103, false);
            IScore recovered = IScore.Stub.asInterface(third);
            int retainedBaseline = recovered.readFixtureEffect(101);
            int beforeWriteDeath = recovered.readFixtureEffect(102);
            int afterWriteDeath = recovered.readFixtureEffect(103);
            int scoreControl = recovered.score(3);
            if (retainedBaseline != 202 || beforeWriteDeath != 0 || afterWriteDeath != 206
                    || scoreControl != 6) {
                throw new AssertionError("Unexpected persisted effects or recovery result");
            }
            Log.i(tag, "effects recovery baseline=202 before_write=0 after_write=206 score=6");
            activity.runOnUiThread(() -> {
                activity.unbindService(this);
                Log.i(tag, "complete after checking persisted effects and unbinding");
                activity.finish();
            });
        } catch (Exception failure) {
            throw new IllegalStateException(failure);
        }
    }

    private IBinder loseReply(IBinder original, int request, boolean beforeWrite)
            throws Exception {
        IScore score = IScore.Stub.asInterface(original);
        int oldPid = score.counters()[0];
        CountDownLatch died = new CountDownLatch(1);
        original.linkToDeath(died::countDown, 0);
        try {
            int exitPoint = beforeWrite ? IScore.EXIT_BEFORE_WRITE : IScore.EXIT_AFTER_WRITE;
            score.writeFixtureEffect(request, exitPoint, tag);
            throw new AssertionError("The client received an unexpected successful reply");
        } catch (DeadObjectException expected) {
            Log.i(tag, "effects request=" + request + " reply=DeadObjectException worker=" + oldPid);
        }
        if (!died.await(10, TimeUnit.SECONDS)) {
            throw new AssertionError("Worker death callback timed out");
        }
        requireDead(original, score);
        IBinder replacement = awaitConnection();
        IScore fresh = IScore.Stub.asInterface(replacement);
        int newPid = fresh.counters()[0];
        if (replacement == original || newPid == oldPid || newPid == Process.myPid()) {
            throw new AssertionError("Expected a new remote worker and proxy");
        }
        int value = fresh.readFixtureEffect(request);
        if (value != (beforeWrite ? 0 : request * 2)) {
            throw new AssertionError("The new worker reported an unexpected stored value");
        }
        Log.i(tag, "effects request=" + request + " persisted=" + value
                + " replacementWorker=" + newPid + " deathRecipient=true");
        return replacement;
    }

    private static void requireDead(IBinder binder, IScore score) throws Exception {
        if (binder.pingBinder()) {
            throw new AssertionError("Original Binder still answers a ping");
        }
        try {
            score.status();
        } catch (DeadObjectException expected) {
            return;
        }
        throw new AssertionError("Original proxy still serves requests");
    }
}
