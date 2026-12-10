static int calls;

int book_provider_score(int value) {
    ++calls;
    return value * 2;
}

int book_provider_calls(void) {
    return calls;
}
