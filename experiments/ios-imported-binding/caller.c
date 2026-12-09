#include <stdio.h>

extern int book_provider_score(int value);

static __attribute__((noinline)) int local_score(int value) {
    return value + 10;
}

int main(int argc, char **argv) {
    (void)argv;
    volatile int input = argc + 2;
    int imported = book_provider_score(input);
    int local = local_score(input);
    printf("unmodified imported=%d local=%d\n", imported, local);
    return imported == 6 && local == 13 ? 0 : 1;
}
