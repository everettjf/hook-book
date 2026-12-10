#include <stdio.h>

__attribute__((noinline)) int book_breakpoint_score(int value) {
    return value * 2 + 1;
}

__attribute__((noinline)) static int local_control(int value) {
    return value + 10;
}

int main(void) {
    const int first = book_breakpoint_score(3);
    const int second = book_breakpoint_score(4);
    const int control = local_control(3);
    printf("first=%d second=%d control=%d\n", first, second, control);
    return first != 7 || second != 9 || control != 13;
}
