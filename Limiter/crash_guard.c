// TameCPU, an unofficial fork of AppPolice
// Copyright (c) 2026 GrazySmash
// SPDX-License-Identifier: GPL-2.0-only

#include <signal.h>
#include <string.h>

#include "crash_guard.h"
#include "proc_cpulim.h"

#define MAX_PIDS 1024

static volatile pid_t _pids[MAX_PIDS];
static volatile sig_atomic_t _count;


// Only async-signal-safe calls are allowed here
static void crash_handler(int signum) {
	proc_cpulim_suspend();		// just clears a flag, so that nothing is stopped again
	for (int i = 0; i < _count; ++i)
		kill(_pids[i], SIGCONT);
	raise(signum);				// SA_RESETHAND: the default action, with a crash report
}


void crash_guard_install(void) {
	static const int signals[] = { SIGABRT, SIGSEGV, SIGBUS, SIGILL, SIGTRAP, SIGFPE };
	struct sigaction action;
	memset(&action, 0, sizeof(action));
	action.sa_handler = crash_handler;
	action.sa_flags = SA_RESETHAND;
	sigemptyset(&action.sa_mask);
	for (size_t i = 0; i < sizeof(signals) / sizeof(signals[0]); ++i)
		sigaction(signals[i], &action, NULL);
}


void crash_guard_set_pids(const pid_t *pids, int count) {
	if (count > MAX_PIDS)
		count = MAX_PIDS;
	_count = 0;
	for (int i = 0; i < count; ++i)
		_pids[i] = pids[i];
	_count = count;
}
