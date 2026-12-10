package org.hookbook.jnilab;

public final class Score {
    static native int score(int value);
    static native int pathCounts();
    static native int loaderContext();
    static native int selectFixtureBinding(Class<?> target, boolean wrap);
    static native int clearFixtureBinding(Class<?> target);

    static int control() {
        return 13;
    }

    public static void main(String[] args) {
        System.load(args[0]);
        int input = Integer.parseInt(args[1]);
        System.out.printf("score=%d control=%d%n", score(input), input + 10);
    }
}
