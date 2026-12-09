#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#include <stdio.h>
#include <stdlib.h>

static int originalCalls;
static int wrapperCalls;
typedef int (*ScoreImplementation)(id, SEL, int);
static ScoreImplementation originalScore;

@interface BookCounter : NSObject
- (int)score:(int)value;
- (int)sibling:(int)value;
@end

@implementation BookCounter
- (int)score:(int)value {
    ++originalCalls;
    return value * 2;
}

- (int)sibling:(int)value {
    return value + 10;
}
@end

static int wrappedScore(id receiver, SEL selector, int value) {
    ++wrapperCalls;
    return originalScore(receiver, selector, value) + 1;
}

static void check(const char *phase, int value, int expected,
                  int expectedOriginal, int expectedWrapper) {
    printf("%s value=%d original=%d wrapper=%d\n",
           phase, value, originalCalls, wrapperCalls);
    if (value != expected || originalCalls != expectedOriginal ||
        wrapperCalls != expectedWrapper) {
        exit(EXIT_FAILURE);
    }
}

int main(void) {
    @autoreleasepool {
        BookCounter *counter = [BookCounter new];
        SEL selector = @selector(score:);
        Class owner = [BookCounter class];
        Method method = class_getInstanceMethod(owner, selector);
        if (!method) {
            return EXIT_FAILURE;
        }

        check("baseline", [counter score:3], 6, 1, 0);
        check("baseline-sibling", [counter sibling:3], 13, 1, 0);
        IMP baseline = method_getImplementation(method);
        originalScore = (ScoreImplementation)baseline;
        IMP wrapper = (IMP)wrappedScore;
        if (method_setImplementation(method, wrapper) != baseline ||
            method_getImplementation(method) != wrapper) {
            return EXIT_FAILURE;
        }

        check("wrapped-dispatch", [counter score:3], 7, 2, 1);
        check("saved-original", originalScore(counter, selector, 3), 6, 3, 1);
        check("wrapped-sibling", [counter sibling:3], 13, 3, 1);

        if (method_getImplementation(method) != wrapper ||
            method_setImplementation(method, baseline) != wrapper ||
            method_getImplementation(method) != baseline) {
            return EXIT_FAILURE;
        }
        check("restored", [counter score:3], 6, 4, 1);
        check("restored-sibling", [counter sibling:3], 13, 4, 1);
    }
    return EXIT_SUCCESS;
}
