#include <stdio.h>

extern int book_elf_score(int value);

__attribute__((noinline)) static int local_control(int value) {
    return value + 10;
}

int main(int argc, char **argv) {
    (void)argv;
    volatile int input = argc + 2;
    printf("score=%d control=%d\n", book_elf_score(input), local_control(input));
    return 0;
}
