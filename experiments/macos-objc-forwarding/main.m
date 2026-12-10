#import <Foundation/Foundation.h>
#include <stdio.h>

@protocol BookScoring
- (int)score:(int)value;
@end

@interface Provider : NSObject <BookScoring>
@property int calls;
@end
@implementation Provider
- (int)score:(int)value {
    self.calls += 1;
    return value * 2;
}
@end

@interface FastForwarder : NSObject
@property (strong) Provider *provider;
@property int redirects;
@end
@implementation FastForwarder
- (id)forwardingTargetForSelector:(SEL)selector {
    if (selector == @selector(score:)) {
        self.redirects += 1;
        return self.provider;
    }
    return [super forwardingTargetForSelector:selector];
}
@end

@interface InvocationProxy : NSProxy
- (instancetype)initWithProvider:(Provider *)provider;
- (int)forwards;
@end
@implementation InvocationProxy {
    Provider *_provider;
    int _forwards;
}
- (instancetype)initWithProvider:(Provider *)provider {
    _provider = provider;
    return self;
}
- (NSMethodSignature *)methodSignatureForSelector:(SEL)selector {
    return selector == @selector(score:) ? [_provider methodSignatureForSelector:selector] : nil;
}
- (void)forwardInvocation:(NSInvocation *)invocation {
    _forwards += 1;
    [invocation invokeWithTarget:_provider];
    int value;
    [invocation getReturnValue:&value];
    value += 1;
    [invocation setReturnValue:&value];
}
- (int)forwards { return _forwards; }
@end

int main(void) {
    @autoreleasepool {
        Provider *provider = [Provider new];
        FastForwarder *fast = [FastForwarder new];
        fast.provider = provider;
        InvocationProxy *proxy = [[InvocationProxy alloc] initWithProvider:provider];
        const int base = [provider score:3];
        const int fastResult = [(id<BookScoring>)fast score:3];
        const int fullResult = [(id<BookScoring>)proxy score:3];
        const int direct = [provider score:3];
        printf("direct=%d fast=%d full=%d direct_again=%d provider=%d redirects=%d invocations=%d\n",
               base, fastResult, fullResult, direct, provider.calls, fast.redirects, proxy.forwards);
        return base != 6 || fastResult != 6 || fullResult != 7 || direct != 6
            || provider.calls != 4 || fast.redirects != 1 || proxy.forwards != 1;
    }
}
