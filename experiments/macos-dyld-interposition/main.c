#include "slot.h"

extern int book_score(int value);
extern int book_provider_control(int value);
extern int book_provider_calls(void);

#ifdef BOOK_INTERPOSE
extern int book_wrapped_calls(void);
extern bool book_check_wrapper_binding(const char *phase, const char *offset);
#endif

static bool check_bindings(const char *phase, char *argv[]) {
#ifdef BOOK_INTERPOSE
    return confirm_binding(phase, "caller", check_bindings, argv[1],
                           "libBookInterpose.dylib", "counted_score")
            && book_check_wrapper_binding(phase, argv[2]);
#else
    return confirm_binding(phase, "caller", check_bindings, argv[1],
                           "libBookProvider.dylib", "book_score");
#endif
}

int main(int argc, char *argv[]) {
#ifdef BOOK_INTERPOSE
    const int expected_args = 3;
#else
    const int expected_args = 2;
#endif
    if (argc != expected_args || !check_bindings("before", argv)) {
        return 2;
    }
    const int score = book_score(3);
    const int control = book_provider_control(3);
    const int provider_calls = book_provider_calls();
    if (!check_bindings("after", argv)) {
        return 2;
    }
#ifdef BOOK_INTERPOSE
    const int calls = book_wrapped_calls();
    printf("interposed score=%d provider_control=%d wrapper_calls=%d provider_calls=%d\n",
           score, control, calls, provider_calls);
    return score != 7 || control != 6 || calls != 1 || provider_calls != 1;
#else
    printf("baseline score=%d provider_control=%d provider_calls=%d\n", score, control, provider_calls);
    return score != 6 || control != 6 || provider_calls != 1;
#endif
}
