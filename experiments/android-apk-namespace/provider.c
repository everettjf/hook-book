#ifndef BOOK_OFFSET
#define BOOK_OFFSET 0
#endif

int book_namespace_score(int value) {
    return value * 2 + BOOK_OFFSET;
}
