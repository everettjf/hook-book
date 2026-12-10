#ifndef BOOK_PROVIDER_OFFSET
#define BOOK_PROVIDER_OFFSET 0
#endif

int book_elf_score(int value) {
    return value * 2 + BOOK_PROVIDER_OFFSET;
}
