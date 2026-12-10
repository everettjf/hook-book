#include "slot.h"

extern int book_score(int value);

static int calls;

static int counted_score(int value) {
    ++calls;
    return book_score(value) + 1;
}

int book_wrapped_calls(void) {
    return calls;
}

__attribute__((used, section("__DATA,__interpose,interposing")))
static const struct {
    int (*replacement)(int);
    int (*replacee)(int);
} score_interpose = { counted_score, book_score };

bool book_check_wrapper_binding(const char *phase, const char *offset) {
    return confirm_binding(phase, "interposer", book_check_wrapper_binding, offset,
                           "libBookProvider.dylib", "book_score");
}
