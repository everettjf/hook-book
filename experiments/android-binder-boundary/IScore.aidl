package org.hookbook.binderlab;

interface IScore {
    int score(int value);
    int status();
    int[] counters();
    oneway void record(int request);
    int[] asynchronousState();
    void release(int request);
    oneway void stopFixtureWorker();
}
