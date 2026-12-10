static int provider_calls;

__declspec(dllexport) int book_score(int value) {
    ++provider_calls;
    return value * 2;
}

__declspec(dllexport) int book_control(int value) {
    return value + 10;
}

__declspec(dllexport) int book_provider_calls(void) {
    return provider_calls;
}
