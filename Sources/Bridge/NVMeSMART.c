// NVMeSMART.c — NVMe SMART health log through Apple's IONVMeSMARTInterface plug-in
// (the interface smartmontools and Stats use). Read-only.
#include "TidyBridge.h"
#include <IOKit/IOKitLib.h>
#include <IOKit/IOCFPlugIn.h>
#include <string.h>

struct tidy_nvme_smart_log {
    uint8_t  critical_warning;
    uint8_t  temperature[2];
    uint8_t  avail_spare;
    uint8_t  spare_thresh;
    uint8_t  percent_used;
    uint8_t  rsvd6[26];
    uint8_t  data_units_read[16];
    uint8_t  data_units_written[16];
    uint8_t  host_reads[16];
    uint8_t  host_writes[16];
    uint8_t  ctrl_busy_time[16];
    uint8_t  power_cycles[16];
    uint8_t  power_on_hours[16];
    uint8_t  unsafe_shutdowns[16];
    uint8_t  media_errors[16];
    uint8_t  num_err_log_entries[16];
    uint32_t warning_temp_time;
    uint32_t critical_comp_time;
    uint16_t temp_sensor[8];
    uint8_t  rsvd216[296];
};

typedef struct TidyNVMeSMARTInterface {
    IUNKNOWN_C_GUTS;
    uint16_t version;
    uint16_t revision;
    IOReturn (*SMARTReadData)(void *interface, struct tidy_nvme_smart_log *data);
} TidyNVMeSMARTInterface;

static uint64_t le64(const uint8_t *p) {
    uint64_t v = 0;
    for (int i = 7; i >= 0; i--) v = (v << 8) | p[i];
    return v;
}

static void copyModel(io_object_t dev, char *out, size_t n) {
    out[0] = 0;
    CFTypeRef ch = IORegistryEntryCreateCFProperty(dev, CFSTR("Device Characteristics"), kCFAllocatorDefault, 0);
    if (ch && CFGetTypeID(ch) == CFDictionaryGetTypeID()) {
        CFStringRef name = CFDictionaryGetValue((CFDictionaryRef)ch, CFSTR("Product Name"));
        if (name && CFGetTypeID(name) == CFStringGetTypeID()) CFStringGetCString(name, out, (CFIndex)n, kCFStringEncodingUTF8);
    }
    if (ch) CFRelease(ch);
}

int tidy_nvme_smart(TidySMART *out, int max) {
    CFUUIDRef userClientType = CFUUIDGetConstantUUIDWithBytes(NULL, 0xAA, 0x0F, 0xA6, 0xF9, 0xC2, 0xD6, 0x45, 0x7F,
                                                              0xB1, 0x0B, 0x59, 0xA1, 0x32, 0x53, 0x29, 0x2F);
    CFUUIDRef smartInterfaceID = CFUUIDGetConstantUUIDWithBytes(NULL, 0xCC, 0xD1, 0xDB, 0x19, 0xFD, 0x9A, 0x4D, 0xAF,
                                                                0xBF, 0x95, 0x12, 0x45, 0x4B, 0x23, 0x0A, 0xB6);
    io_iterator_t it = 0;
    if (IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOBlockStorageDevice"), &it) != KERN_SUCCESS) return 0;
    int count = 0;
    io_object_t dev;
    while ((dev = IOIteratorNext(it)) && count < max) {
        CFTypeRef cap = IORegistryEntryCreateCFProperty(dev, CFSTR("NVMe SMART Capable"), kCFAllocatorDefault, 0);
        Boolean capable = cap && CFGetTypeID(cap) == CFBooleanGetTypeID() && CFBooleanGetValue((CFBooleanRef)cap);
        if (cap) CFRelease(cap);
        if (!capable) { IOObjectRelease(dev); continue; }

        IOCFPlugInInterface **plugin = NULL;
        SInt32 score = 0;
        if (IOCreatePlugInInterfaceForService(dev, userClientType, kIOCFPlugInInterfaceID, &plugin, &score) == KERN_SUCCESS && plugin) {
            TidyNVMeSMARTInterface **smart = NULL;
            if ((*plugin)->QueryInterface(plugin, CFUUIDGetUUIDBytes(smartInterfaceID), (LPVOID *)&smart) == S_OK && smart) {
                struct tidy_nvme_smart_log log;
                memset(&log, 0, sizeof(log));
                if ((*smart)->SMARTReadData(smart, &log) == kIOReturnSuccess) {
                    TidySMART *s = &out[count];
                    memset(s, 0, sizeof(*s));
                    copyModel(dev, s->model, sizeof(s->model));
                    int kelvin = log.temperature[0] | (log.temperature[1] << 8);
                    s->temperature = kelvin > 273 ? kelvin - 273 : 0;
                    s->percentUsed = log.percent_used;
                    s->availableSpare = log.avail_spare;
                    s->spareThreshold = log.spare_thresh;
                    s->criticalWarning = log.critical_warning;
                    s->bytesRead = (double)le64(log.data_units_read) * 512000.0;
                    s->bytesWritten = (double)le64(log.data_units_written) * 512000.0;
                    s->powerOnHours = le64(log.power_on_hours);
                    s->powerCycles = le64(log.power_cycles);
                    s->unsafeShutdowns = le64(log.unsafe_shutdowns);
                    s->mediaErrors = le64(log.media_errors);
                    count++;
                }
                (*smart)->Release(smart);
            }
            IODestroyPlugInInterface(plugin);
        }
        IOObjectRelease(dev);
    }
    IOObjectRelease(it);
    return count;
}
