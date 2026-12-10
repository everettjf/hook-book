#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

__attribute__((noinline)) int book_target(int input) {
    return input * 2;
}

__attribute__((noinline)) int book_control(int input) {
    return input + 10;
}

int main(int argc, char *argv[]) {
    if (argc != 2) return EXIT_FAILURE;
    int result;
    if (strcmp(argv[1], "target") == 0) {
        result = book_target(3);
        if (result != 6) return EXIT_FAILURE;
    } else if (strcmp(argv[1], "control") == 0) {
        result = book_control(3);
        if (result != 13) return EXIT_FAILURE;
    } else {
        return EXIT_FAILURE;
    }
    printf("pid=%ld route=%s result=%d\n", (long)getpid(), argv[1], result);
    return EXIT_SUCCESS;
}
