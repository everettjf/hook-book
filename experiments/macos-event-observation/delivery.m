#import <AppKit/AppKit.h>
#import <CoreGraphics/CoreGraphics.h>
#include <stdio.h>
#include <unistd.h>

struct observation {
    int64_t marker;
    unsigned tap_hits;
    unsigned app_hits;
    unsigned monitor_hits;
    unsigned timeout_notifications;
    unsigned user_input_disable_notifications;
};

static CGEventRef observe(CGEventTapProxy proxy, CGEventType type, CGEventRef event, void *info) {
    (void)proxy;
    struct observation *state = info;
    if (type == kCGEventTapDisabledByTimeout) {
        ++state->timeout_notifications;
    } else if (type == kCGEventTapDisabledByUserInput) {
        ++state->user_input_disable_notifications;
    }
    if (type == kCGEventMouseMoved &&
            CGEventGetIntegerValueField(event, kCGEventSourceUserData) == state->marker) {
        ++state->tap_hits;
    }
    return event;
}

static int phase(const char *label, struct observation *state, bool local) {
    state->marker++;
    state->tap_hits = 0;
    state->app_hits = 0;
    state->monitor_hits = 0;
    CGEventRef cursor = CGEventCreate(NULL);
    if (cursor == NULL) {
        return 0;
    }
    CGPoint point = CGEventGetLocation(cursor);
    CFRelease(cursor);
    CGEventRef event = CGEventCreateMouseEvent(NULL, kCGEventMouseMoved, point, kCGMouseButtonLeft);
    if (event == NULL) {
        return 0;
    }
    CGEventSetIntegerValueField(event, kCGEventSourceUserData, state->marker);
    if (local) {
        NSEvent *queued = [NSEvent eventWithCGEvent:event];
        if (queued == nil) {
            CFRelease(event);
            return 0;
        }
        [NSApp postEvent:queued atStart:NO];
    } else {
        CGEventPostToPid(getpid(), event);
    }
    CFRelease(event);
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:0.25];
    while (deadline.timeIntervalSinceNow > 0) {
        NSEvent *next = [NSApp nextEventMatchingMask:NSEventMaskMouseMoved untilDate:deadline
                inMode:NSDefaultRunLoopMode dequeue:YES];
        if (next.CGEvent && CGEventGetIntegerValueField(next.CGEvent, kCGEventSourceUserData) == state->marker) {
            ++state->app_hits;
            [NSApp sendEvent:next];
        }
    }
    printf("phase=%s route=%s tap=%u app=%u monitor=%u\n", label, local ? "appkit-queue" : "own-pid",
        state->tap_hits, state->app_hits, state->monitor_hits);
    return !local || (state->tap_hits == 0 && state->app_hits == 1);
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
        [NSApp finishLaunching];
        printf("preflight_listen=%d preflight_post=%d\n", CGPreflightListenEventAccess(), CGPreflightPostEventAccess());
        struct observation state = { .marker = ((int64_t)getpid() << 16) + 0x5100 };
        if (!phase("baseline", &state, false) || !phase("local_baseline", &state, true)) {
            return 1;
        }
        CFMachPortRef tap = CGEventTapCreateForPid(getpid(), kCGHeadInsertEventTap, kCGEventTapOptionListenOnly,
            CGEventMaskBit(kCGEventMouseMoved), observe, &state);
        printf("tap_created=%d\n", tap != NULL);
        if (!tap) {
            return 2;
        }
        CFRunLoopSourceRef source = CFMachPortCreateRunLoopSource(NULL, tap, 0);
        if (source == NULL) {
            CFMachPortInvalidate(tap);
            CFRelease(tap);
            return 3;
        }
        CFRunLoopAddSource(CFRunLoopGetCurrent(), source, kCFRunLoopDefaultMode);
        CGEventTapEnable(tap, true);
        struct observation *context = &state;
        id monitor = [NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskMouseMoved handler:
            ^NSEvent *(NSEvent *incoming) {
                if (incoming.CGEvent &&
                        CGEventGetIntegerValueField(incoming.CGEvent, kCGEventSourceUserData) == context->marker) {
                    ++context->monitor_hits;
                }
                return incoming;
            }];
        bool enabled = CGEventTapIsEnabled(tap);
        printf("tap_enabled=%d\n", enabled);
        int enabled_posts = phase("enabled", &state, false) && phase("local_enabled", &state, true);
        bool monitor_observed = state.monitor_hits == 1;
        if (monitor) {
            [NSEvent removeMonitor:monitor];
        }
        CGEventTapEnable(tap, false);
        bool disabled = !CGEventTapIsEnabled(tap);
        printf("tap_disabled=%d\n", disabled);
        int disabled_post = phase("disabled", &state, false);
        CFRunLoopRemoveSource(CFRunLoopGetCurrent(), source, kCFRunLoopDefaultMode);
        CFMachPortInvalidate(tap);
        CFRelease(source);
        CFRelease(tap);
        int restored_posts = phase("restored", &state, false) && phase("local_restored", &state, true);
        printf("tap_disable_timeout=%u tap_disable_user_input=%u\n",
            state.timeout_notifications, state.user_input_disable_notifications);
        return !(enabled && enabled_posts && monitor_observed && disabled && disabled_post &&
            restored_posts && state.monitor_hits == 0);
    }
}
