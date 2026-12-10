package org.hookbook.binderlab;

import android.app.Service;
import android.content.Intent;
import android.os.IBinder;
import android.os.Parcel;
import android.os.Process;
import android.os.RemoteException;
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
