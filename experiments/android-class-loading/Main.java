package org.hookbook.loaderlab;

import dalvik.system.InMemoryDexClassLoader;
import java.lang.reflect.InvocationTargetException;
import java.lang.reflect.Proxy;
import java.nio.ByteBuffer;
import java.nio.file.Files;
import java.nio.file.Paths;

public final class Main {
    private static Score load(String path) throws ReflectiveOperationException, java.io.IOException {
        ByteBuffer bytecode = ByteBuffer.wrap(Files.readAllBytes(Paths.get(path)));
        ClassLoader owner = new InMemoryDexClassLoader(bytecode, Score.class.getClassLoader());
        Class<? extends Score> type =
            Class.forName("org.hookbook.loaderlab.Provider", true, owner).asSubclass(Score.class);
        if (type.getClassLoader() != owner) {
            throw new IllegalStateException("Unexpected parent definition");
        }
        return type.getDeclaredConstructor().newInstance();
    }

    public static void main(String[] args) throws ReflectiveOperationException, java.io.IOException {
        Score baseline = load(args[0]);
        Score alternate = load(args[1]);
        if (!baseline.getClass().getName().equals(alternate.getClass().getName())
                || baseline.getClass().isInstance(alternate)
                || baseline.getClass().getClassLoader() == alternate.getClass().getClassLoader()) {
            throw new AssertionError("Expected same name and distinct definitions");
        }

        int[] observed = {0};
        Score proxy = (Score)Proxy.newProxyInstance(Score.class.getClassLoader(), new Class<?>[] {Score.class},
            (receiver, method, arguments) -> {
                try {
                    Object returned = method.invoke(alternate, arguments);
                    if (method.getDeclaringClass() == Score.class && method.getName().equals("score")) {
                        ++observed[0];
                        return (Integer)returned + 1;
                    }
                    return returned;
                } catch (InvocationTargetException failure) {
                    throw failure.getCause();
                }
            });

        int baselineResult = baseline.score(3);
        int alternateResult = alternate.score(3);
        int proxyResult = proxy.score(3);
        int directAgain = alternate.score(3);
        System.out.printf("same_name=true distinct_loaders=true baseline=%d alternate=%d proxy=%d direct_again=%d handler=%d%n",
                          baselineResult, alternateResult, proxyResult, directAgain, observed[0]);
        if (baselineResult != 6 || alternateResult != 8 || proxyResult != 9
                || directAgain != 8 || observed[0] != 1 || !Proxy.isProxyClass(proxy.getClass())) {
            throw new AssertionError("Unexpected dispatch");
        }
    }
}
