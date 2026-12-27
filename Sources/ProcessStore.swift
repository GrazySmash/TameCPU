// TameCPU, an unofficial fork of AppPolice
// Copyright (c) 2026 GrazySmash
// SPDX-License-Identifier: GPL-2.0-only

import AppKit
import ServiceManagement

func L(_ key: String) -> String { NSLocalizedString(key, comment: "") }

enum SortKey: Int { case name = 0, pid = 1, cpu = 2 }

struct ProcessItem: Identifiable, Equatable {
	enum Kind { case app, background, system }
	let pid: pid_t
	let name: String
	let icon: NSImage
	let kind: Kind
	var id: pid_t { pid }
}

/// Maps the slider position (0...1) to a limit, where 1.0 is 100% of one core.
/// The first half covers 1–100%, the second half the remaining cores,
/// and the far right end means "no limit".
enum LimitScale {
	static let cores = Double(system_ncpu())
	private static let offZone = 0.95

	static func limit(at position: Double) -> Double? {
		guard position <= offZone else { return nil }
		let p = max(0, position / offZone)
		guard cores > 2 else { return max(0.01, (p * cores * 100).rounded() / 100) }
		if p <= 0.5 { return max(0.01, (p * 200).rounded() / 100) }
		// Above 100% exact values are hard to hit, so snap to tens of percent
		return ((1 + (p - 0.5) * 2 * (cores - 1)) * 10).rounded() / 10
	}

	static func position(of limit: Double?) -> Double {
		guard let limit else { return 1 }
		return loadFraction(limit) * offZone
	}

	static func loadFraction(_ value: Double) -> Double {
		let v = min(max(value, 0), cores)
		guard cores > 2 else { return v / cores }
		return v <= 1 ? v / 2 : 0.5 + (v - 1) / (cores - 1) / 2
	}
}

@MainActor
final class ProcessStore: ObservableObject {
	private enum Key {
		static let sort = "APSortBy", ascending = "APOrderAsc"
		static let system = "APShowSystemProcesses"
		static let restore = "APRestoreApplicationLimits"
		static let limits = "APApplicationLimits"
		static let interval = "APProcCpulimTaskScheduleInterval"
	}

	@Published private(set) var items: [ProcessItem] = []
	@Published private(set) var loads: [pid_t: Double] = [:]
	@Published private(set) var limits: [pid_t: Double] = [:]
	/// Processes that macOS does not let us inspect, so they cannot be limited
	@Published private(set) var denied: Set<pid_t> = []
	@Published private(set) var paused = false

	@Published var sortKey: SortKey { didSet { defaults.set(sortKey.rawValue, forKey: Key.sort); refresh() } }
	@Published var ascending: Bool { didSet { defaults.set(ascending, forKey: Key.ascending); refresh() } }
	@Published var showSystem: Bool { didSet { defaults.set(showSystem, forKey: Key.system); refresh() } }
	@Published var restoreLimits: Bool { didSet { defaults.set(restoreLimits, forKey: Key.restore) } }
	@Published private(set) var launchAtLogin = SMAppService.mainApp.status == .enabled
	@Published private(set) var loginError: String?

	/// CPU usage is sampled only while the panel is on screen
	var isPanelVisible = false {
		didSet {
			guard isPanelVisible, !oldValue else { return }
			samples = [:]
			loads = [:]
			refresh()
			// A first reading soon after opening, instead of a full tick later
			DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in self?.refresh() }
		}
	}

	private let defaults = UserDefaults.standard
	private var samples: [pid_t: (cpu: UInt64, time: UInt64)] = [:]
	private var icons: [pid_t: NSImage] = [:]
	private var knownPids: Set<pid_t> = []
	private var timer: Timer?
	private let toolIcon = NSWorkspace.shared.icon(for: .unixExecutable)

	init() {
		defaults.register(defaults: [Key.ascending: true, Key.interval: 30_000_000])
		sortKey = SortKey(rawValue: defaults.integer(forKey: Key.sort)) ?? .name
		ascending = defaults.bool(forKey: Key.ascending)
		showSystem = defaults.bool(forKey: Key.system)
		restoreLimits = defaults.bool(forKey: Key.restore)
		let interval = defaults.integer(forKey: Key.interval)
		_ = proc_cpulim_schedule_interval(UInt32(clamping: interval), nil)

		crash_guard_install()

		let center = NSWorkspace.shared.notificationCenter
		for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
			center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
				MainActor.assumeIsolated { self?.refresh() }
			}
		}
		refresh()

		let timer = Timer(timeInterval: 2, repeats: true) { [weak self] _ in
			MainActor.assumeIsolated { self?.tick() }
		}
		timer.tolerance = 0.3
		RunLoop.main.add(timer, forMode: .common)
		self.timer = timer
	}

	// MARK: Limits

	func setLimit(_ limit: Double?, for item: ProcessItem) {
		var stored = defaults.dictionary(forKey: Key.limits) ?? [:]
		stored[item.name] = limit
		defaults.set(stored, forKey: Key.limits)
		apply(limit, to: item.pid)
	}

	func togglePause() {
		paused.toggle()
		if paused { proc_cpulim_suspend() } else { proc_cpulim_resume() }
	}

	private func apply(_ limit: Double?, to pid: pid_t) {
		limits[pid] = limit
		crash_guard_set_pids(Array(limits.keys), Int32(limits.count))
		_ = proc_cpulim_set(pid, Float(limit ?? 0))
		if limits.isEmpty {
			paused = false
		} else if !paused {
			proc_cpulim_resume()
		}
	}

	private func tick() {
		if isPanelVisible { refresh() } else { pruneLimits() }
		// The limiter ignores a resume request while it is still winding down,
		// so repeat it. This does nothing if the limiter is already running.
		if !limits.isEmpty, !paused { proc_cpulim_resume() }
	}

	private func pruneLimits() {
		for pid in limits.keys where kill(pid, 0) == -1 && errno == ESRCH { apply(nil, to: pid) }
	}

	// MARK: Process list

	func refresh() {
		let ownPid = getpid()
		var result: [ProcessItem] = []
		var seen: Set<pid_t> = [ownPid]

		for app in NSWorkspace.shared.runningApplications {
			let pid = app.processIdentifier
			guard pid > 0, seen.insert(pid).inserted else { continue }
			let fallback = app.bundleURL?.deletingPathExtension().lastPathComponent
				?? app.executableURL?.lastPathComponent ?? "PID \(pid)"
			// Some system agents have a name made only of invisible characters
			let name = app.localizedName.flatMap { $0.contains(where: \.isLetter) || $0.contains(where: \.isNumber) ? $0 : nil } ?? fallback
			let icon = icons[pid] ?? app.icon ?? toolIcon
			icons[pid] = icon
			result.append(ProcessItem(pid: pid, name: name, icon: icon,
			                          kind: app.activationPolicy == .regular ? .app : .background))
		}
		if showSystem {
			for (pid, name) in Self.userProcesses() where seen.insert(pid).inserted {
				result.append(ProcessItem(pid: pid, name: name, icon: toolIcon, kind: .system))
			}
		}

		pruneLimits()
		restoreStoredLimits(result)
		icons = icons.filter { seen.contains($0.key) }
		if isPanelVisible { sampleLoads(result) }

		result.sort(by: isOrderedBefore)
		if result != items { items = result }
	}

	private func isOrderedBefore(_ a: ProcessItem, _ b: ProcessItem) -> Bool {
		let order: ComparisonResult
		switch sortKey {
		case .name: order = a.name.localizedStandardCompare(b.name)
		case .pid: order = .orderedSame
		case .cpu:
			// The natural direction for load is "busiest first"
			let (x, y) = (loads[a.pid] ?? 0, loads[b.pid] ?? 0)
			order = x == y ? .orderedSame : (x > y ? .orderedAscending : .orderedDescending)
		}
		if order == .orderedSame { return ascending ? a.pid < b.pid : a.pid > b.pid }
		return (order == .orderedAscending) == ascending
	}

	private func restoreStoredLimits(_ list: [ProcessItem]) {
		let new = list.filter { !knownPids.contains($0.pid) }
		knownPids = Set(list.map(\.pid))
		guard restoreLimits, let stored = defaults.dictionary(forKey: Key.limits) else { return }
		for item in new where limits[item.pid] == nil {
			if let limit = stored[item.name] as? Double, limit > 0 { apply(limit, to: item.pid) }
		}
	}

	private func sampleLoads(_ list: [ProcessItem]) {
		var newLoads: [pid_t: Double] = [:]
		var newSamples: [pid_t: (cpu: UInt64, time: UInt64)] = [:]
		var newDenied: Set<pid_t> = []
		for item in list {
			// Access does not change during a process lifetime, no need to ask again
			if denied.contains(item.pid) {
				newDenied.insert(item.pid)
				continue
			}
			errno = 0
			let cpu = get_proc_cputime(item.pid)
			if cpu == 0 && errno != 0 {
				if errno == EPERM { newDenied.insert(item.pid) }
				continue
			}
			let now = get_timestamp()
			if let last = samples[item.pid], cpu >= last.cpu, now > last.time {
				// Too short an interval gives a noisy reading: keep the previous one
				if now - last.time < 300_000_000 {
					newSamples[item.pid] = last
					newLoads[item.pid] = loads[item.pid]
					continue
				}
				newLoads[item.pid] = Double(cpu - last.cpu) / Double(now - last.time)
			}
			newSamples[item.pid] = (cpu, now)
		}
		samples = newSamples
		loads = newLoads
		if denied != newDenied { denied = newDenied }
	}

	/// All processes of the current user
	private static func userProcesses() -> [(pid_t, String)] {
		let size = proc_listpids(UInt32(PROC_UID_ONLY), getuid(), nil, 0)
		guard size > 0 else { return [] }
		var pids = [pid_t](repeating: 0, count: Int(size) / MemoryLayout<pid_t>.stride)
		let used = proc_listpids(UInt32(PROC_UID_ONLY), getuid(), &pids, size)
		var path = [CChar](repeating: 0, count: 4096)
		return pids.prefix(Int(max(used, 0)) / MemoryLayout<pid_t>.stride).compactMap { pid in
			guard pid > 0, proc_pidpath(pid, &path, UInt32(path.count)) > 0 else { return nil }
			let name = (String(cString: path) as NSString).lastPathComponent
			return name.isEmpty ? nil : (pid, name)
		}
	}

	// MARK: Launch at login

	func setLaunchAtLogin(_ enabled: Bool) {
		loginError = nil
		do {
			if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
		} catch {
			loginError = error.localizedDescription
		}
		launchAtLogin = SMAppService.mainApp.status == .enabled
	}

	// MARK: Shutdown

	/// Processes must never be left stopped after TameCPU exits
	func releaseAll() {
		proc_cpulim_suspend_wait()
		for pid in limits.keys { kill(pid, SIGCONT) }
	}
}
