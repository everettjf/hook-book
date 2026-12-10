static int calls;

__attribute__((noinline)) static int local_score(int value) {
    return value * 2;
}

int book_score(int value) {
    ++calls;
    return local_score(value);
}

int book_provider_calls(void) {
    return calls;
}

int book_provider_control(int value) {
    return local_score(value);
}
