// IOReportBridge.c — subscribe to one IOReport group and sample its simple integer channels.
// libIOReport is private, so it is loaded with dlopen; everything degrades to NULL if missing.
#include "TidyBridge.h"
#include <dlfcn.h>
#include <stdlib.h>

typedef struct IOReportSubscription *IOReportSubscriptionRef;
typedef CFDictionaryRef (*CopyChannelsInGroupFn)(CFStringRef, CFStringRef, uint64_t, uint64_t, uint64_t);
typedef IOReportSubscriptionRef (*CreateSubscriptionFn)(void *, CFMutableDictionaryRef, CFMutableDictionaryRef *, uint64_t, CFTypeRef);
typedef CFDictionaryRef (*CreateSamplesFn)(IOReportSubscriptionRef, CFMutableDictionaryRef, CFTypeRef);
typedef CFStringRef (*ChannelStrFn)(CFDictionaryRef);
typedef int (*ChannelFormatFn)(CFDictionaryRef);
typedef int64_t (*SimpleIntFn)(CFDictionaryRef, int32_t *);

static struct {
    int loaded;
    CopyChannelsInGroupFn copyChannelsInGroup;
    CreateSubscriptionFn createSubscription;
    CreateSamplesFn createSamples;
    ChannelStrFn subGroup, channelName;
    ChannelFormatFn format;
    SimpleIntFn simpleInt;
} gIOR;

static int loadIOReport(void) {
    if (gIOR.loaded) return gIOR.loaded > 0;
    void *h = dlopen("/usr/lib/libIOReport.dylib", RTLD_NOW);
    if (!h) { gIOR.loaded = -1; return 0; }
    gIOR.copyChannelsInGroup = (CopyChannelsInGroupFn)dlsym(h, "IOReportCopyChannelsInGroup");
    gIOR.createSubscription = (CreateSubscriptionFn)dlsym(h, "IOReportCreateSubscription");
    gIOR.createSamples = (CreateSamplesFn)dlsym(h, "IOReportCreateSamples");
    gIOR.subGroup = (ChannelStrFn)dlsym(h, "IOReportChannelGetSubGroup");
    gIOR.channelName = (ChannelStrFn)dlsym(h, "IOReportChannelGetChannelName");
    gIOR.format = (ChannelFormatFn)dlsym(h, "IOReportChannelGetFormat");
    gIOR.simpleInt = (SimpleIntFn)dlsym(h, "IOReportSimpleGetIntegerValue");
    int ok = gIOR.copyChannelsInGroup && gIOR.createSubscription && gIOR.createSamples &&
             gIOR.subGroup && gIOR.channelName && gIOR.simpleInt;
    gIOR.loaded = ok ? 1 : -1;
    return ok;
}

struct TidyIOReport {
    IOReportSubscriptionRef sub;
    CFMutableDictionaryRef channels;
    CFMutableDictionaryRef subscribed;
};

TidyIOReport *tidy_ior_open(const char *group) {
    if (!loadIOReport()) return NULL;
    CFStringRef g = CFStringCreateWithCString(NULL, group, kCFStringEncodingUTF8);
    CFDictionaryRef c = gIOR.copyChannelsInGroup(g, NULL, 0, 0, 0);
    CFRelease(g);
    if (!c) return NULL;
    TidyIOReport *r = calloc(1, sizeof(*r));
    if (!r) { CFRelease(c); return NULL; }
    r->channels = CFDictionaryCreateMutableCopy(NULL, 0, c);
    CFRelease(c);
    r->sub = gIOR.createSubscription(NULL, r->channels, &r->subscribed, 0, NULL);
    if (!r->sub || !r->subscribed) { tidy_ior_close(r); return NULL; }
    return r;
}

CFDictionaryRef tidy_ior_sample(TidyIOReport *r) {
    if (!r || !r->sub) return NULL;
    CFDictionaryRef smp = gIOR.createSamples(r->sub, r->subscribed, NULL);
    if (!smp) return NULL;
    CFMutableDictionaryRef out = CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    CFArrayRef arr = (CFArrayRef)CFDictionaryGetValue(smp, CFSTR("IOReportChannels"));
    if (arr && CFGetTypeID(arr) == CFArrayGetTypeID()) {
        for (CFIndex i = 0; i < CFArrayGetCount(arr); i++) {
            CFDictionaryRef ch = (CFDictionaryRef)CFArrayGetValueAtIndex(arr, i);
            if (gIOR.format && gIOR.format(ch) != 1) continue;   // 1 = simple integer
            CFStringRef sg = gIOR.subGroup(ch);
            CFStringRef nm = gIOR.channelName(ch);
            if (!nm) continue;
            CFStringRef key = CFStringCreateWithFormat(NULL, NULL, CFSTR("%@/%@"), sg ? sg : CFSTR("-"), nm);
            int64_t v = gIOR.simpleInt(ch, NULL);
            CFNumberRef num = CFNumberCreate(NULL, kCFNumberSInt64Type, &v);
            CFDictionarySetValue(out, key, num);
            CFRelease(key);
            CFRelease(num);
        }
    }
    CFRelease(smp);
    return out;
}

void tidy_ior_close(TidyIOReport *r) {
    if (!r) return;
    if (r->channels) CFRelease(r->channels);
    if (r->subscribed) CFRelease(r->subscribed);
    if (r->sub) CFRelease((CFTypeRef)r->sub);
    free(r);
}
