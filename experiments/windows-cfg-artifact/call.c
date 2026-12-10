typedef int (*operation)(int);

static __declspec(noinline) int double_input(int value) { return value * 2; }
static __declspec(noinline) int increment_input(int value) { return value + 1; }
static __declspec(noinline) int offset_input(int value) { return value + 10; }

static operation volatile operations[] = {double_input, increment_input};

__declspec(dllexport) int indirect_call(unsigned choice, int input) {
    return operations[choice & 1](input) + 2;
}
__declspec(dllexport) int direct_call(int input) {
    return offset_input(input) + 2;
}
