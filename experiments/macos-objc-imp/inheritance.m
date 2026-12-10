#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#include <stdio.h>
#include <stdlib.h>

typedef int (*ScoreImplementation)(id, SEL, int);
static ScoreImplementation original;
static int parentCalls;
static int localCalls;

@interface BookBase : NSObject
- (int)score:(int)value;
@end
@implementation BookBase
- (int)score:(int)value {
    return value * 2;
}
@end

@interface BookLeft : BookBase
- (int)scoreViaSuper:(int)value;
@end
@implementation BookLeft
- (int)scoreViaSuper:(int)value {
    return [super score:value];
}
@end

@interface BookLeftChild : BookLeft
@end
@implementation BookLeftChild
@end

@interface BookRight : BookBase
@end
@implementation BookRight
@end

@interface BookExplicitOverride : BookBase
@end
@implementation BookExplicitOverride
- (int)score:(int)value {
    return value + 40;
}
@end

static int parentScore(id receiver, SEL selector, int value) {
    ++parentCalls;
    return original(receiver, selector, value) + 1;
}

static int localScore(id receiver, SEL selector, int value) {
    ++localCalls;
    return original(receiver, selector, value) + 2;
}

static void require(BOOL passed, const char *label) {
    if (!passed) {
        fprintf(stderr, "%s\n", label);
        exit(EXIT_FAILURE);
    }
}

static Method ownMethod(Class owner, SEL selector) {
    unsigned int count = 0;
    Method *methods = class_copyMethodList(owner, &count);
    Method found = NULL;
    for (unsigned int i = 0; i < count; i++) {
        if (method_getName(methods[i]) == selector) {
            found = methods[i];
            break;
        }
    }
    free(methods);
    return found;
}

static void check(const char *phase, NSArray<BookBase *> *objects,
                  int base, int left, int child, int right, int override, int superResult,
                  int expectedParentCalls, int expectedLocalCalls) {
    int actualBase = [objects[0] score:3];
    int actualLeft = [objects[1] score:3];
    int actualChild = [objects[2] score:3];
    int actualRight = [objects[3] score:3];
    int actualOverride = [objects[4] score:3];
    int actualSuper = [(BookLeft *)objects[2] scoreViaSuper:3];
    printf("inheritance %s base=%d left=%d child=%d right=%d override=%d super=%d "
           "parent_calls=%d local_calls=%d\n", phase, actualBase, actualLeft, actualChild, actualRight,
           actualOverride, actualSuper, parentCalls, localCalls);
    require(actualBase == base && actualLeft == left && actualChild == child
            && actualRight == right && actualOverride == override && actualSuper == superResult
            && parentCalls == expectedParentCalls && localCalls == expectedLocalCalls, phase);
}

int main(void) {
    @autoreleasepool {
        NSArray<BookBase *> *objects = @[[BookBase new], [BookLeft new], [BookLeftChild new],
                                         [BookRight new], [BookExplicitOverride new]];
        SEL selector = @selector(score:);
        Class base = [BookBase class];
        Class left = [BookLeft class];
        Class child = [BookLeftChild class];
        Class right = [BookRight class];
        Method inherited = class_getInstanceMethod(left, selector);
        require(inherited && inherited == ownMethod(base, selector)
                && inherited == class_getInstanceMethod(child, selector)
                && inherited == class_getInstanceMethod(right, selector)
                && !ownMethod(left, selector) && !ownMethod(child, selector)
                && !ownMethod(right, selector), "expected the superclass record");
        const IMP baseline = method_getImplementation(inherited);
        original = (ScoreImplementation)baseline;
        puts("inheritance baseline lookup=shared_base_record own_left=0 own_child=0 own_right=0");

        check("baseline", objects, 6, 6, 6, 6, 43, 6, 0, 0);
        check("repeated_baseline", objects, 6, 6, 6, 6, 43, 6, 0, 0);
        require(method_setImplementation(inherited, (IMP)parentScore) == baseline, "replace superclass");
        check("parent_replacement", objects, 7, 7, 7, 7, 43, 7, 5, 0);

        require(class_addMethod(left, selector, (IMP)localScore, method_getTypeEncoding(inherited)),
                "add left method record");
        Method local = ownMethod(left, selector);
        require(local && local != inherited && class_getInstanceMethod(child, selector) == local
                && class_getInstanceMethod(right, selector) == inherited, "compare defining records");
        check("local_override", objects, 7, 8, 8, 7, 43, 7, 8, 2);
        require(original(objects[2], selector, 3) == 6 && parentCalls == 8 && localCalls == 2,
                "saved IMP must call original directly");
        puts("inheritance saved_imp value=6 parent_calls=8 local_calls=2");

        require(method_getImplementation(inherited) == (IMP)parentScore
                && method_setImplementation(inherited, baseline) == (IMP)parentScore, "restore superclass");
        check("parent_restored", objects, 6, 8, 8, 6, 43, 6, 8, 4);

        require(method_getImplementation(local) == (IMP)localScore
                && method_setImplementation(local, baseline) == (IMP)localScore, "restore local behavior");
        check("values_restored", objects, 6, 6, 6, 6, 43, 6, 8, 4);
        require(ownMethod(left, selector) == local && class_getInstanceMethod(child, selector) == local,
                "local method record persists");
        puts("inheritance recovery values_restored=1 own_left=1 child_uses_left_record=1");
    }
    return EXIT_SUCCESS;
}
