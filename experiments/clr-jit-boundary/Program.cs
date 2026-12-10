using System;
using System.Runtime.CompilerServices;

internal static class Program
{
    [MethodImpl(MethodImplOptions.NoInlining)]
    private static int ScoreBoundary(int input) => input * 2;

    [MethodImpl(MethodImplOptions.AggressiveInlining)]
    private static int ScoreInline(int input) => input * 2 + 1;

    [MethodImpl(MethodImplOptions.NoInlining)]
    private static int CallBoundary(int input) => ScoreBoundary(input) + ScoreInline(input);

    private static int Main(string[] args)
    {
        int input = int.Parse(args[0]);
        int result = CallBoundary(input);
        Console.WriteLine($"input={input} result={result}");
        return result == input * 4 + 1 ? 0 : 1;
    }
}
