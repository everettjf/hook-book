package org.hookbook.binderlab;

import android.app.Service;
import android.content.Intent;
import android.content.SharedPreferences;
import android.os.IBinder;
import android.os.Parcel;
import android.os.Process;
import android.os.RemoteException;
import android.util.Log;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicInteger;

public class ScoreService extends Service {
    private final AtomicInteger methods = new AtomicInteger();
    private final AtomicInteger transactions = new AtomicInteger();
    private final AtomicInteger asyncTransactions = new AtomicInteger();
    private final AtomicInteger oneWayTransactions = new AtomicInteger();
    private final AtomicInteger entered = new AtomicInteger();
    private final AtomicInteger completed = new AtomicInteger();
    private final CountDownLatch gate = new CountDownLatch(1);
    private volatile int receiverTid;

    private SharedPreferences fixtureEffects() {
        if (!(this instanceof Worker)) {
            throw new IllegalStateException("This control requires the private worker");
        }
        return getSharedPreferences("fixture-effects", MODE_PRIVATE);
    }

    private final IScore.Stub endpoint = new IScore.Stub() {
        @Override
        public int score(int value) {
            methods.incrementAndGet();
            return value * 2;
        }

        @Override
        public int status() {
            return 13;
        }

        @Override
        public int[] counters() {
            return new int[] {Process.myPid(), methods.get(), transactions.get()};
        }

        @Override
        public void record(int request) {
            receiverTid = Process.myTid();
            entered.set(request);
            try {
                if (!gate.await(10, TimeUnit.SECONDS)) {
                    throw new IllegalStateException("Completion gate timed out");
                }
            } catch (InterruptedException interrupted) {
                Thread.currentThread().interrupt();
                throw new IllegalStateException(interrupted);
            }
            completed.set(request);
        }

        @Override
        public int[] asynchronousState() {
            return new int[] {entered.get(), completed.get(), receiverTid,
                    asyncTransactions.get(), oneWayTransactions.get()};
        }

        @Override
        public void release(int request) {
            if (entered.get() != request) {
                throw new IllegalArgumentException("Unexpected request");
            }
            gate.countDown();
        }

        @Override
        public void stopFixtureWorker() {
            if (ScoreService.this instanceof Worker) {
                Process.killProcess(Process.myPid());
            }
        }

        @Override
        public int writeFixtureEffect(int request, int exitPoint, String tag) {
            SharedPreferences effects = fixtureEffects();
            if (exitPoint < RETURN_AFTER_WRITE || exitPoint > EXIT_AFTER_WRITE) {
                throw new IllegalArgumentException("Unexpected fixture exit point");
            }
            if (exitPoint == EXIT_BEFORE_WRITE) {
                Log.i(tag, "worker request=" + request + " checkpoint=before_write pid=" + Process.myPid());
                Process.killProcess(Process.myPid());
                throw new AssertionError("Worker did not exit before writing");
            }
            int value = request * 2;
            if (!effects.edit().putInt(Integer.toString(request), value).commit()) {
                throw new IllegalStateException("Fixture write failed");
            }
            Log.i(tag, "worker request=" + request + " checkpoint=write_confirmed pid=" + Process.myPid());
            if (exitPoint == EXIT_AFTER_WRITE) {
                Process.killProcess(Process.myPid());
                throw new AssertionError("Worker did not exit after writing");
            }
            return value;
        }

        @Override
        public int readFixtureEffect(int request) {
            return fixtureEffects().getInt(Integer.toString(request), 0);
        }

        @Override
        public boolean onTransact(int code, Parcel data, Parcel reply, int flags)
                throws RemoteException {
            if (code == TRANSACTION_score) {
                transactions.incrementAndGet();
            } else if (code == TRANSACTION_record) {
                asyncTransactions.incrementAndGet();
                if ((flags & IBinder.FLAG_ONEWAY) != 0) {
                    oneWayTransactions.incrementAndGet();
                }
            }
            return super.onTransact(code, data, reply, flags);
        }
    };

    @Override
    public IBinder onBind(Intent intent) {
        return endpoint;
    }

    public static final class Worker extends ScoreService {}
}
