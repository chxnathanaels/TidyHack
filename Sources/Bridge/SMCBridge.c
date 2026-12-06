// SMCBridge.c — read-only AppleSMC access (same user-client protocol as smcFanControl / Stats).
#include "TidyBridge.h"
#include <IOKit/IOKitLib.h>
#include <string.h>

#define KERNEL_INDEX_SMC 2
#define SMC_CMD_READ_BYTES 5
#define SMC_CMD_READ_INDEX 8
#define SMC_CMD_READ_KEYINFO 9

typedef struct { unsigned char major, minor, build, reserved; uint16_t release; } SMCVers;
typedef struct { uint16_t version, length; uint32_t cpuPLimit, gpuPLimit, memPLimit; } SMCPLimit;
typedef struct { uint32_t dataSize; uint32_t dataType; unsigned char dataAttributes; } SMCKeyInfo;
typedef struct {
    uint32_t key;
    SMCVers vers;
    SMCPLimit pLimitData;
    SMCKeyInfo keyInfo;
    unsigned char result, status, data8;
    uint32_t data32;
    unsigned char bytes[32];
} SMCKeyData;

static io_connect_t gConn = 0;

static uint32_t fourcc(const char *s) {
    return ((uint32_t)(unsigned char)s[0] << 24) | ((uint32_t)(unsigned char)s[1] << 16) |
           ((uint32_t)(unsigned char)s[2] << 8) | (uint32_t)(unsigned char)s[3];
}
static void unfourcc(uint32_t v, char out[5]) {
    out[0] = (char)(v >> 24); out[1] = (char)(v >> 16); out[2] = (char)(v >> 8); out[3] = (char)v; out[4] = 0;
}

int tidy_smc_open(void) {
    if (gConn) return 1;
    io_service_t svc = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"));
    if (!svc) return 0;
    kern_return_t kr = IOServiceOpen(svc, mach_task_self(), 0, &gConn);
    IOObjectRelease(svc);
    if (kr != KERN_SUCCESS) { gConn = 0; return 0; }
    return 1;
}

void tidy_smc_close(void) {
    if (gConn) IOServiceClose(gConn);
    gConn = 0;
}

static kern_return_t smcCall(SMCKeyData *in, SMCKeyData *out) {
    size_t outSize = sizeof(SMCKeyData);
    return IOConnectCallStructMethod(gConn, KERNEL_INDEX_SMC, in, sizeof(SMCKeyData), out, &outSize);
}

static int readRaw(const char *key, SMCKeyInfo *info, unsigned char bytes[32]) {
    if (!gConn && !tidy_smc_open()) return 0;
    SMCKeyData in, out;
    memset(&in, 0, sizeof(in)); memset(&out, 0, sizeof(out));
    in.key = fourcc(key);
    in.data8 = SMC_CMD_READ_KEYINFO;
    if (smcCall(&in, &out) != KERN_SUCCESS || out.result != 0) return 0;
    *info = out.keyInfo;
    if (info->dataSize == 0 || info->dataSize > 32) return 0;
    memset(&out, 0, sizeof(out));
    in.keyInfo.dataSize = info->dataSize;
    in.data8 = SMC_CMD_READ_BYTES;
    if (smcCall(&in, &out) != KERN_SUCCESS || out.result != 0) return 0;
    memcpy(bytes, out.bytes, 32);
    return 1;
}

int tidy_smc_key_count(void) {
    double v = 0; char t[5];
    if (!tidy_smc_read("#KEY", &v, t)) return 0;
    return (int)v;
}

int tidy_smc_key_at(int index, char out[5]) {
    if (!gConn && !tidy_smc_open()) return 0;
    SMCKeyData in, o;
    memset(&in, 0, sizeof(in)); memset(&o, 0, sizeof(o));
    in.data8 = SMC_CMD_READ_INDEX;
    in.data32 = (uint32_t)index;
    if (smcCall(&in, &o) != KERN_SUCCESS || o.result != 0) return 0;
    unfourcc(o.key, out);
    return 1;
}

int tidy_smc_read(const char *key, double *value, char type[5]) {
    SMCKeyInfo info; unsigned char b[32];
    if (strlen(key) != 4 || !readRaw(key, &info, b)) return 0;
    unfourcc(info.dataType, type);
    uint16_t be16 = (uint16_t)((b[0] << 8) | b[1]);
    if (!strcmp(type, "ui8 ")) { *value = b[0]; return 1; }
    if (!strcmp(type, "ui16")) { *value = be16; return 1; }
    if (!strcmp(type, "ui32")) { *value = (double)(((uint32_t)b[0] << 24) | ((uint32_t)b[1] << 16) | ((uint32_t)b[2] << 8) | b[3]); return 1; }
    if (!strcmp(type, "sp78")) { *value = (int16_t)be16 / 256.0; return 1; }
    if (!strcmp(type, "sp87")) { *value = (int16_t)be16 / 128.0; return 1; }
    if (!strcmp(type, "sp96")) { *value = (int16_t)be16 / 64.0; return 1; }
    if (!strcmp(type, "spb4")) { *value = (int16_t)be16 / 16.0; return 1; }
    if (!strcmp(type, "spf0")) { *value = (int16_t)be16; return 1; }
    if (!strcmp(type, "sp5a")) { *value = be16 / 1024.0; return 1; }
    if (!strcmp(type, "sp69")) { *value = be16 / 512.0; return 1; }
    if (!strcmp(type, "fpe2")) { *value = be16 / 4.0; return 1; }
    if (!strcmp(type, "flt ")) { float f; memcpy(&f, b, 4); *value = f; return 1; }
    return 0;
}
