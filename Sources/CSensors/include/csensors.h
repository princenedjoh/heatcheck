#pragma once
#include <stdbool.h>

/// Opens the System Management Controller for reading. Safe to call more than once.
bool vt_smc_open(void);
/// Reads a numeric SMC key (e.g. "F0Ac", "TCXC"). Read-only: nothing is ever written to the SMC.
bool vt_smc_read(const char *key, double *value);
/// CPU speed macOS currently allows, 0–100. 100 when no limit is set, -1 if unknown.
int vt_cpu_speed_limit(void);
/// Swap usage in megabytes.
bool vt_swap(double *total_mb, double *used_mb);
/// Working directory of a process. Returns length written, or 0.
int vt_proc_cwd(int pid, char *buf, int len);
/// Temperature sensors exposed through the HID event system (the source on Apple Silicon).
/// Fills up to `max` names (each `name_len` bytes, in one flat buffer) and values in °C. Returns the count.
int vt_hid_temps(char *names, int name_len, double *values, int max);
/// True on Apple Silicon.
bool vt_is_arm(void);
