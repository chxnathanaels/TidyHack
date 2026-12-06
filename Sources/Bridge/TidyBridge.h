// TidyBridge.h — small C/ObjC helpers for things that are awkward in Swift:
// SMC, Apple Silicon HID sensors, NVMe SMART, 64-bit network counters, IOReport.
#ifndef TidyBridge_h
#define TidyBridge_h

#include <CoreFoundation/CoreFoundation.h>
#include <stdint.h>
#include <libproc.h>

// ---- SMC (AppleSMC user client) --------------------------------------------
int tidy_smc_open(void);                        // 1 ok
void tidy_smc_close(void);
int tidy_smc_key_count(void);                   // value of #KEY, 0 if unavailable
int tidy_smc_key_at(int index, char out[5]);    // 1 ok, out = 4 chars + NUL
// Reads and decodes a numeric key. type receives the 4-char SMC type. 1 ok.
int tidy_smc_read(const char *key, double *value, char type[5]);

// ---- Apple Silicon HID temperature sensors ---------------------------------
// Returns { sensor name : temperature °C } or NULL. Empty on Intel.
CFDictionaryRef tidy_hid_temperatures(void) CF_RETURNS_RETAINED;

// ---- NVMe SMART -------------------------------------------------------------
typedef struct {
    char model[96];
    int temperature;        // °C
    int percentUsed;        // 0-255 (100 - life)
    int availableSpare;
    int spareThreshold;
    int criticalWarning;
    double bytesRead;
    double bytesWritten;
    uint64_t powerOnHours;
    uint64_t powerCycles;
    uint64_t unsafeShutdowns;
    uint64_t mediaErrors;
} TidySMART;
// Fills up to max drives that report "NVMe SMART Capable". Returns count.
int tidy_nvme_smart(TidySMART *out, int max);

// ---- Network ----------------------------------------------------------------
// 64-bit totals over all non-loopback interfaces that are up. 1 ok.
int tidy_net_totals(uint64_t *inBytes, uint64_t *outBytes);

// ---- IOReport (loaded with dlopen) ------------------------------------------
typedef struct TidyIOReport TidyIOReport;
TidyIOReport *tidy_ior_open(const char *group);      // NULL if unavailable
// Returns { "subgroup/channel" : value } for the subscribed group, or NULL.
CFDictionaryRef tidy_ior_sample(TidyIOReport *r) CF_RETURNS_RETAINED;
void tidy_ior_close(TidyIOReport *r);

#endif
