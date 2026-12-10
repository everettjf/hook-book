__declspec(dllimport) int book_score(int value);

__declspec(noinline) static int local_score(int value) {
    return value + 10;
}

int mainCRTStartup(void) {
    volatile int input = 3;
    const int imported = book_score(input);
    const int local = local_score(input);
    return imported == 6 && local == 13 ? 0 : 1;
}
