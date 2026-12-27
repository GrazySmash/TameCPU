// TameCPU, an unofficial fork of AppPolice
// Copyright (c) 2026 GrazySmash
// SPDX-License-Identifier: GPL-2.0-only

#ifndef TameCPU_crash_guard_h
#define TameCPU_crash_guard_h

#include <sys/types.h>

// Install handlers that wake limited processes if TameCPU itself crashes.
// SIGKILL cannot be caught, so a force quit is not covered.
void crash_guard_install(void);

// Remember which processes are limited now. Call from one thread only.
void crash_guard_set_pids(const pid_t *pids, int count);

#endif
