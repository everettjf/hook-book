using System;

namespace Profiler.Tests;

// The harness launches the upstream application directly with RunTest.
enum ProfileeOptions { OptimizationSensitive }

static class ProfilerTestRunner
{
    public static int Run(string profileePath, string testName, Guid profilerClsid, ProfileeOptions profileeOptions)
        => throw new InvalidOperationException("Launch the owned fixture with the RunTest argument.");
}
