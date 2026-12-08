#include "csensors.h"
#include <IOKit/IOKitLib.h>
#include <IOKit/pwr_mgt/IOPMLib.h>
#include <CoreFoundation/CoreFoundation.h>
#include <libproc.h>
#include <sys/sysctl.h>
#include <string.h>

// ---- SMC (read-only) -------------------------------------------------------
typedef struct { char major, minor, build, reserved[1]; UInt16 release; } Vers;
typedef struct { UInt16 version, length; UInt32 cpuPLimit, gpuPLimit, memPLimit; } PLimit;
typedef struct { UInt32 dataSize; UInt32 dataType; char dataAttributes; } KeyInfo;
typedef struct { UInt32 key; Vers vers; PLimit pLimitData; KeyInfo keyInfo; char result, status, data8; UInt32 data32; unsigned char bytes[32]; } SMCKeyData;

static io_connect_t conn = 0;

static UInt32 k2u(const char *s) { return ((UInt32)s[0] << 24) | ((UInt32)s[1] << 16) | ((UInt32)s[2] << 8) | (UInt32)s[3]; }
static void u2k(UInt32 v, char *s) { s[0] = v >> 24; s[1] = v >> 16; s[2] = v >> 8; s[3] = v; s[4] = 0; }

static kern_return_t call(SMCKeyData *in, SMCKeyData *out) {
    size_t o = sizeof(SMCKeyData);
    return IOConnectCallStructMethod(conn, 2, in, sizeof(SMCKeyData), out, &o);
}

bool vt_smc_open(void) {
    if (conn) return true;
    io_service_t s = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"));
    if (!s) return false;
    kern_return_t r = IOServiceOpen(s, mach_task_self(), 0, &conn);
    IOObjectRelease(s);
    if (r != kIOReturnSuccess) { conn = 0; return false; }
    return true;
}

bool vt_smc_read(const char *key, double *value) {
    if (!vt_smc_open() || strlen(key) != 4) return false;
    SMCKeyData in = {0}, out = {0};
    in.key = k2u(key); in.data8 = 9;                     // 9 = key info
    if (call(&in, &out) != kIOReturnSuccess || out.result) return false;
    UInt32 n = out.keyInfo.dataSize; char t[5]; u2k(out.keyInfo.dataType, t);
    in.keyInfo.dataSize = n; in.data8 = 5;               // 5 = read bytes
    memset(&out, 0, sizeof out);
    if (call(&in, &out) != kIOReturnSuccess || out.result) return false;
    unsigned char *b = out.bytes;
    if (!strcmp(t, "sp78")) { *value = ((signed char)b[0]) + b[1] / 256.0; return true; }
    if (!strcmp(t, "flt ") && n == 4) { float f; memcpy(&f, b, 4); *value = f; return true; }
    if (!strcmp(t, "fpe2")) { *value = ((b[0] << 8) | b[1]) / 4.0; return true; }
    if (!strcmp(t, "ui8 ")) { *value = b[0]; return true; }
    if (!strcmp(t, "ui16")) { *value = (b[0] << 8) | b[1]; return true; }
    if (!strcmp(t, "ui32")) { *value = ((UInt32)b[0] << 24) | (b[1] << 16) | (b[2] << 8) | b[3]; return true; }
    return false;
}

// ---- CPU speed limit (same number as `pmset -g therm`) ----------------------
int vt_cpu_speed_limit(void) {
    CFDictionaryRef d = NULL;
    IOReturn r = IOPMCopyCPUPowerStatus(&d);
    if (r == kIOReturnNotFound) return 100;              // no limit in force
    if (r != kIOReturnSuccess || !d) return -1;
    int v = -1;
    CFNumberRef n = CFDictionaryGetValue(d, CFSTR("CPU_Speed_Limit"));
    if (n) CFNumberGetValue(n, kCFNumberIntType, &v);
    CFRelease(d);
    return v;
}

// ---- swap -------------------------------------------------------------------
bool vt_swap(double *total_mb, double *used_mb) {
    struct xsw_usage x; size_t n = sizeof x;
    if (sysctlbyname("vm.swapusage", &x, &n, NULL, 0) != 0) return false;
    *total_mb = x.xsu_total / 1048576.0; *used_mb = x.xsu_used / 1048576.0;
    return true;
}

// ---- process working directory ------------------------------------------------
int vt_proc_cwd(int pid, char *buf, int len) {
    struct proc_vnodepathinfo vpi;
    if (proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &vpi, sizeof vpi) <= 0) return 0;
    strlcpy(buf, vpi.pvi_cdir.vip_path, len);
    return (int)strlen(buf);
}

// ---- HID temperature sensors (private but long-stable API, used by most Mac sensor tools) ----
#include <IOKit/hidsystem/IOHIDEventSystemClient.h>
#include <IOKit/hidsystem/IOHIDServiceClient.h>
typedef struct __IOHIDEvent *HIDEventRef;
extern IOHIDEventSystemClientRef IOHIDEventSystemClientCreate(CFAllocatorRef allocator);
extern int IOHIDEventSystemClientSetMatching(IOHIDEventSystemClientRef client, CFDictionaryRef match);
extern HIDEventRef IOHIDServiceClientCopyEvent(IOHIDServiceClientRef service, int64_t type, int32_t options, int64_t timestamp);
extern double IOHIDEventGetFloatValue(HIDEventRef event, int32_t field);

#define kHIDEventTypeTemperature 15
static IOHIDEventSystemClientRef hid = NULL;
static CFArrayRef hidServices = NULL;

int vt_hid_temps(char *names, int name_len, double *values, int max) {
    if (!hid) {
        hid = IOHIDEventSystemClientCreate(kCFAllocatorDefault);
        if (!hid) return 0;
        int page = 0xff00, usage = 5;
        CFNumberRef p = CFNumberCreate(NULL, kCFNumberIntType, &page), u = CFNumberCreate(NULL, kCFNumberIntType, &usage);
        const void *k[] = { CFSTR("PrimaryUsagePage"), CFSTR("PrimaryUsage") }, *v[] = { p, u };
        CFDictionaryRef match = CFDictionaryCreate(NULL, k, v, 2, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
        IOHIDEventSystemClientSetMatching(hid, match);
        CFRelease(match); CFRelease(p); CFRelease(u);
        hidServices = IOHIDEventSystemClientCopyServices(hid);
    }
    if (!hidServices) return 0;
    int n = 0;
    for (CFIndex i = 0; i < CFArrayGetCount(hidServices) && n < max; i++) {
        IOHIDServiceClientRef s = (IOHIDServiceClientRef)CFArrayGetValueAtIndex(hidServices, i);
        CFTypeRef name = IOHIDServiceClientCopyProperty(s, CFSTR("Product"));
        if (!name) continue;
        HIDEventRef e = IOHIDServiceClientCopyEvent(s, kHIDEventTypeTemperature, 0, 0);
        if (e) {
            double t = IOHIDEventGetFloatValue(e, kHIDEventTypeTemperature << 16);
            if (t > 0 && t < 150 && CFGetTypeID(name) == CFStringGetTypeID() &&
                CFStringGetCString((CFStringRef)name, names + n * name_len, name_len, kCFStringEncodingUTF8)) {
                values[n++] = t;
            }
            CFRelease((CFTypeRef)e);
        }
        CFRelease(name);
    }
    return n;
}

bool vt_is_arm(void) {
#if defined(__arm64__)
    return true;
#else
    int v = 0; size_t n = sizeof v;   // Intel build running under Rosetta on Apple Silicon
    return sysctlbyname("sysctl.proc_translated", &v, &n, NULL, 0) == 0 && v == 1;
#endif
}
