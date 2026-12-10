#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#include <stdio.h>

@interface BookScore : NSObject
- (int)score:(int)input;
@end
@implementation BookScore
- (int)score:(int)input { return input * 2; }
@end

@interface BookAlternate : BookScore
@end
@implementation BookAlternate
- (int)score:(int)input { return [super score:input] + 1; }
@end

@interface BookBlockScore : BookScore
@end
@implementation BookBlockScore
- (int)score:(int)input { return [super score:input]; }
@end

static int class_route(void) {
    BookScore *first = [BookScore new];
    BookScore *sibling = [BookScore new];
    Class old = object_getClass(first);
    Class alternate = [BookAlternate class];
    const int baseline = [first score:3];
    if (class_getSuperclass(alternate) != old ||
        class_getInstanceSize(old) != class_getInstanceSize(alternate)) {
        return 1;
    }
    Class previous = object_setClass(first, alternate);
    const int matches = object_getClass(first) == alternate;
    const int changed = [first score:3];
    const int control = [sibling score:3];
    Class removed = object_setClass(first, old);
    const int restored = [first score:3];
    printf("class baseline=%d changed=%d sibling=%d restored=%d class_matches=%d\n",
           baseline, changed, control, restored, matches);
    return previous != old || removed != alternate || object_getClass(first) != old
        || baseline != 6 || changed != 7 || control != 6 || restored != 6 || !matches;
}

static int block_route(void) {
    BookBlockScore *first = [BookBlockScore new];
    BookBlockScore *sibling = [BookBlockScore new];
    BookScore *control = [BookScore new];
    SEL selector = @selector(score:);
    Method method = class_getInstanceMethod([BookBlockScore class], selector);
    const int baseline = [first score:3];
    const int offset = 2;
    __block unsigned calls = 0;
    IMP replacement = imp_implementationWithBlock(^int(BookBlockScore *receiver, int input) {
        (void)receiver;
        ++calls;
        return input * 2 + offset;
    });
    IMP original = method_setImplementation(method, replacement);
    const int changed = [first score:3];
    const int same_class = [sibling score:3];
    const int other_class = [control score:3];
    IMP removed = method_setImplementation(method, original);
    const BOOL released = imp_removeBlock(replacement);
    const int restored = [first score:3];
    printf("block baseline=%d changed=%d same_class=%d other_class=%d restored=%d calls=%u released=%d\n",
           baseline, changed, same_class, other_class, restored, calls, released);
    return removed != replacement || !released || baseline != 6 || changed != 8
        || same_class != 8 || other_class != 6 || restored != 6 || calls != 2;
}

int main(void) {
    @autoreleasepool {
        return class_route() || block_route();
    }
}
