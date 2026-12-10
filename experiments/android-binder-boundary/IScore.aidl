package org.hookbook.binderlab;

interface IScore {
    int score(int value);
    int status();
    int[] counters();
    oneway void record(int request);
    int[] asynchronousState();
    void release(int request);
    oneway void stopFixtureWorker();
    const int RETURN_AFTER_WRITE = 0;
    const int EXIT_BEFORE_WRITE = 1;
    const int EXIT_AFTER_WRITE = 2;
    int writeFixtureEffect(int request, int exitPoint, String tag);
    int readFixtureEffect(int request);
}
