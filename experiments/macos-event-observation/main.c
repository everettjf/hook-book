#include <CoreGraphics/CoreGraphics.h>
#include <stdio.h>

int main(void) {
    uint32_t count = 0;
    CGError result = CGGetEventTapList(0, NULL, &count);
    printf("Quartz inventory status=%d (count-only query; count withheld)\n", result);
    return result != kCGErrorSuccess;
}
