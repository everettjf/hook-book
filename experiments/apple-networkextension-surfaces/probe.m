#import <NetworkExtension/NetworkExtension.h>
#import <objc/runtime.h>
#include <stdio.h>
#include <string.h>

#if defined(BOOK_FLOW_FILTER)
#define BOOK_CLASS NEFilterDataProvider
#elif defined(BOOK_PACKET_FILTER)
#define BOOK_CLASS NEFilterPacketProvider
#elif defined(BOOK_DNS_PROXY)
#define BOOK_CLASS NEDNSProxyProvider
#elif defined(BOOK_TRANSPARENT_PROXY)
#define BOOK_CLASS NETransparentProxyProvider
#elif defined(BOOK_PACKET_TUNNEL)
#define BOOK_CLASS NEPacketTunnelProvider
#else
#error Select one provider or manager
#endif

#define NAME_OF(klass) STRINGIFY(klass)
#define STRINGIFY(klass) #klass

int main(void) {
    // Class metadata only. Do not create or configure providers.
    Class klass = [BOOK_CLASS class];
    const char *name = klass ? class_getName(klass) : "missing";
    printf("runtime_class=%s\n", name);
    return strcmp(name, NAME_OF(BOOK_CLASS)) != 0;
}
