#define _POSIX_C_SOURCE 200809L
#include <errno.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <sys/prctl.h>
#include <sys/ptrace.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

static volatile sig_atomic_t signal_calls;

static void count_signal(int signum) {
    (void)signum;
    ++signal_calls;
}

static int self_tracer(void) {
    FILE *file = fopen("/proc/self/status", "r");
    if (file == NULL) {
        return -1;
    }
    int tracer = -1;
    char line[128];
    while (fgets(line, sizeof line, file)) {
        if (sscanf(line, "TracerPid: %d", &tracer) == 1) {
            break;
        }
    }
    fclose(file);
    return tracer;
}

static int tracee(int traced) {
    struct sigaction action = { .sa_handler = count_signal };
    sigemptyset(&action.sa_mask);
    if (sigaction(SIGUSR1, &action, NULL) != 0) {
        return 10;
    }

    // The launcher can leave SIGUSR1 blocked across exec. Normalize the fixture child.
    sigset_t selected;
    sigemptyset(&selected);
    sigaddset(&selected, SIGUSR1);
    if (sigprocmask(SIG_UNBLOCK, &selected, NULL) != 0) {
        return 16;
    }

    pid_t parent = getppid();
    if (traced && (ptrace(PTRACE_TRACEME, 0, (void *)0, (void *)0) != 0 ||
            raise(SIGSTOP) != 0)) {
        perror("tracee register or stop");
        return 11;
    }

    int tracer_before = self_tracer();
    if (raise(SIGUSR1) != 0) {
        return 12;
    }
    int first = signal_calls;
    if (raise(SIGUSR1) != 0) {
        return 13;
    }
    int second = signal_calls;
    if (traced && raise(SIGSTOP) != 0) {
        return 14;
    }
    int tracer_after = self_tracer();
    if (raise(SIGUSR1) != 0) {
        return 15;
    }
    printf("tracee mode=%s tracer_before=%s tracer_after=%s signal_counts=%d,%d,%d\n",
        traced ? "traced" : "plain",
        tracer_before == parent ? "parent" : tracer_before == 0 ? "none" : "unexpected",
        tracer_after == 0 ? "none" : "unexpected", first, second, (int)signal_calls);
    return !(tracer_before == (traced ? parent : 0) && tracer_after == 0 &&
        first == (traced ? 0 : 1) && second == (traced ? 1 : 2) &&
        signal_calls == (traced ? 2 : 3));
}

static pid_t wait_child(pid_t child, int *status) {
    struct timespec deadline;
    if (clock_gettime(CLOCK_MONOTONIC, &deadline) != 0) {
        return -1;
    }
    deadline.tv_sec += 5;
    const struct timespec pause = { .tv_nsec = 5000000 };
    for (;;) {
        pid_t result = waitpid(child, status, WNOHANG);
        if (result > 0 || (result == -1 && errno != EINTR)) {
            return result;
        }
        struct timespec now;
        if (clock_gettime(CLOCK_MONOTONIC, &now) != 0) {
            return -1;
        }
        if (now.tv_sec > deadline.tv_sec ||
                (now.tv_sec == deadline.tv_sec && now.tv_nsec >= deadline.tv_nsec)) {
            errno = ETIMEDOUT;
            return -1;
        }
        nanosleep(&pause, NULL);
    }
}

static int continue_stop(pid_t child, int *reaped, int stopped_signal, int delivered_signal,
        int detach, const char *description) {
    int status;
    if (wait_child(child, &status) != child) {
        perror("wait for trace stop");
        return 0;
    }
    if (!WIFSTOPPED(status)) {
        *reaped = WIFEXITED(status) || WIFSIGNALED(status);
        fprintf(stderr, "unexpected wait status=%d\n", status);
        return 0;
    }
    siginfo_t info;
    if (WSTOPSIG(status) != stopped_signal ||
            ptrace(PTRACE_GETSIGINFO, child, (void *)0, (void *)&info) != 0 ||
            info.si_signo != stopped_signal) {
        fprintf(stderr, "unexpected signal-delivery stop=%d\n", WSTOPSIG(status));
        return 0;
    }
    int request = detach ? PTRACE_DETACH : PTRACE_CONT;
    if (ptrace(request, child, (void *)0, (void *)(uintptr_t)delivered_signal) != 0) {
        perror("resume tracee");
        return 0;
    }
    printf("tracer %s stop_signal=%d delivered_signal=%d\n", description, stopped_signal, delivered_signal);
    return 1;
}

static int run_case(int traced) {
    pid_t child = fork();
    if (child < 0) {
        perror("fork");
        return 0;
    }
    if (child == 0) {
        _exit(tracee(traced));
    }

    int reaped = 0;
    int progressed = !traced || (
        continue_stop(child, &reaped, SIGSTOP, 0, 0, "startup") &&
        continue_stop(child, &reaped, SIGUSR1, 0, 0, "suppressed") &&
        continue_stop(child, &reaped, SIGUSR1, SIGUSR1, 0, "delivered") &&
        continue_stop(child, &reaped, SIGSTOP, 0, 1, "detached")
    );
    int status = 0;
    if (progressed && wait_child(child, &status) == child) {
        reaped = WIFEXITED(status) || WIFSIGNALED(status);
    }
    if (!reaped) {
        kill(child, SIGKILL);
        while (waitpid(child, &status, 0) == -1 && errno == EINTR) {
            continue;
        }
        return 0;
    }
    return progressed && WIFEXITED(status) && WEXITSTATUS(status) == 0;
}

int main(int argc, char **argv) {
    setvbuf(stdout, NULL, _IONBF, 0);
    if (argc == 2 && strcmp(argv[1], "--report-context") == 0) {
        FILE *context = fopen("/proc/self/attr/current", "r");
        char label[256];
        if (context == NULL) {
            return 2;
        }
        if (fgets(label, sizeof label, context) == NULL) {
            fclose(context);
            return 2;
        }
        fclose(context);
        label[strcspn(label, "\n")] = '\0';
        sigset_t inherited;
        if (sigprocmask(SIG_SETMASK, NULL, &inherited) != 0) {
            return 2;
        }
        printf("native_uid=%u dumpable=%d sigusr1_blocked=%d context=%s\n",
            (unsigned)getuid(), prctl(PR_GET_DUMPABLE, 0L, 0L, 0L, 0L),
            sigismember(&inherited, SIGUSR1), label);
    }
    if (!run_case(0) || !run_case(1) || !run_case(0)) {
        return 1;
    }
    printf("Verified baseline, trace stops, detach and fresh baseline\n");
    return 0;
}
