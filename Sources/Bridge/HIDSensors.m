// HIDSensors.m — Apple Silicon temperature sensors through IOHIDEventSystem
// (vendor page 0xff00, usage 5; the method MenuMeters and Stats use).
#import <Foundation/Foundation.h>
#include <IOKit/hidsystem/IOHIDEventSystemClient.h>
#include "TidyBridge.h"

typedef struct __IOHIDEvent *IOHIDEventRef;
typedef struct __IOHIDServiceClient *IOHIDServiceClientRef;
#define kTidyHIDEventTypeTemperature 15
#define TidyHIDEventFieldBase(type) ((type) << 16)

extern IOHIDEventSystemClientRef IOHIDEventSystemClientCreate(CFAllocatorRef allocator);
extern int IOHIDEventSystemClientSetMatching(IOHIDEventSystemClientRef client, CFDictionaryRef match);
extern IOHIDEventRef IOHIDServiceClientCopyEvent(IOHIDServiceClientRef, int64_t, int32_t, int64_t);
extern double IOHIDEventGetFloatValue(IOHIDEventRef event, int32_t field);

CFDictionaryRef tidy_hid_temperatures(void) {
#if defined(__arm64__)
    static IOHIDEventSystemClientRef client = NULL;
    if (!client) {
        client = IOHIDEventSystemClientCreate(kCFAllocatorDefault);
        if (!client) return NULL;
        NSDictionary *match = @{ @"PrimaryUsagePage": @(0xff00), @"PrimaryUsage": @(5) };
        IOHIDEventSystemClientSetMatching(client, (__bridge CFDictionaryRef)match);
    }
    CFArrayRef services = IOHIDEventSystemClientCopyServices(client);
    if (!services) return NULL;
    NSMutableDictionary *out = [NSMutableDictionary dictionary];
    for (CFIndex i = 0; i < CFArrayGetCount(services); i++) {
        IOHIDServiceClientRef svc = (IOHIDServiceClientRef)CFArrayGetValueAtIndex(services, i);
        CFTypeRef nameRef = IOHIDServiceClientCopyProperty((IOHIDServiceClientRef)svc, CFSTR("Product"));
        NSString *name = CFBridgingRelease(nameRef);
        IOHIDEventRef ev = IOHIDServiceClientCopyEvent(svc, kTidyHIDEventTypeTemperature, 0, 0);
        if (!ev) continue;
        double v = IOHIDEventGetFloatValue(ev, TidyHIDEventFieldBase(kTidyHIDEventTypeTemperature));
        CFRelease(ev);
        if (name.length && v > 0 && v < 150) out[name] = @(v);
    }
    CFRelease(services);
    return (CFDictionaryRef)CFBridgingRetain(out);
#else
    return NULL;
#endif
}
