// TameCPU, an unofficial fork of AppPolice
// Copyright (c) 2026 GrazySmash
// SPDX-License-Identifier: GPL-2.0-only

import SwiftUI

// Without Xcode the `@State` macro plugin is not available, while the
// property wrapper behind it is. The alias makes the compiler use the latter.
typealias ViewState = SwiftUI.State

@MainActor
final class PanelState: ObservableObject {
	enum Tab { case apps, background }
	@Published var tab = Tab.apps
	@Published var showsSettings = false
	@Published var search = ""
	@Published var expanded: pid_t?

	func reset() {
		showsSettings = false
		search = ""
		expanded = nil
	}
}

struct PanelView: View {
	static let windowSize = CGSize(width: 540, height: 640)
	private static let margin: CGFloat = 30		// room for the shadow the glass draws itself

	@EnvironmentObject private var ui: PanelState
	@Environment(\.colorScheme) private var colorScheme

	/// Keeps text readable over a bright or busy wallpaper
	private var tint: Color { colorScheme == .dark ? .black.opacity(0.45) : .white.opacity(0.35) }

	var body: some View {
		VStack(spacing: 0) {
			if ui.showsSettings { SettingsView() } else { ProcessListView() }
		}
		.frame(width: Self.windowSize.width - Self.margin * 2)
		// Not Glass.tint(): that one disappears when the panel loses focus
		.background(tint, in: .rect(cornerRadius: 22))
		.glassEffect(.regular, in: .rect(cornerRadius: 22))
		.padding(.horizontal, Self.margin)
		.frame(maxHeight: .infinity, alignment: .top)
		.animation(.smooth(duration: 0.22), value: ui.showsSettings)
		.animation(.smooth(duration: 0.22), value: ui.expanded)
	}
}

// MARK: - Shared pieces

struct IconButton: View {
	let symbol: String
	let help: String
	var isOn = false
	let action: () -> Void
	@ViewState private var hovering = false

	var body: some View {
		Button(action: action) {
			Image(systemName: symbol)
				.font(.system(size: 13, weight: .medium))
				.foregroundStyle(isOn || hovering ? .primary : .secondary)
				.frame(width: 28, height: 28)
				.background(.primary.opacity(isOn ? 0.14 : hovering ? 0.07 : 0), in: .rect(cornerRadius: 8))
				.contentShape(.rect)
		}
		.buttonStyle(.plain)
		.onHover { hovering = $0 }
		.help(help)
		.accessibilityLabel(help)
		.accessibilityAddTraits(isOn ? .isSelected : [])
	}
}

struct SectionTitle: View {
	let text: String
	var body: some View {
		Text(text)
			.font(.system(size: 11, weight: .bold))
			.textCase(.uppercase)
			.kerning(1)
			.foregroundStyle(.secondary)
			.frame(maxWidth: .infinity, alignment: .leading)
			.frame(height: ProcessListView.titleHeight)
			.padding(.horizontal, 4)
			.accessibilityAddTraits(.isHeader)
	}
}

func percent(_ value: Double) -> String { "\(Int((value * 100).rounded()))%" }

// MARK: - Process list

struct ProcessListView: View {
	static let titleHeight: CGFloat = 28
	static let rowHeight: CGFloat = 42
	static let detailsHeight: CGFloat = 40
	static let spacing: CGFloat = 4
	private static let maxListHeight: CGFloat = 470

	@EnvironmentObject private var store: ProcessStore
	@EnvironmentObject private var ui: PanelState

	private struct Section: Identifiable {
		let title: String
		let items: [ProcessItem]
		var id: String { title }
	}

	private var sections: [Section] {
		let query = ui.search.trimmingCharacters(in: .whitespaces)
		let found = query.isEmpty ? store.items : store.items.filter {
			$0.name.localizedCaseInsensitiveContains(query) || String($0.pid) == query
		}
		let limited = found.filter { store.limits[$0.pid] != nil }
		let rest = found.filter { store.limits[$0.pid] == nil }
		var result = [Section(title: L("Limited"), items: limited)]
		// A search looks everywhere, regardless of the selected tab
		if ui.tab == .apps || !query.isEmpty {
			result.append(Section(title: L("Applications"), items: rest.filter { $0.kind == .app }))
		}
		if ui.tab == .background || !query.isEmpty {
			result.append(Section(title: L("Background"), items: rest.filter { $0.kind == .background }))
			result.append(Section(title: L("System"), items: rest.filter { $0.kind == .system }))
		}
		return result.filter { !$0.items.isEmpty }
	}

	private func height(of sections: [Section]) -> CGFloat {
		let rows = sections.reduce(0) { $0 + $1.items.count }
		var height = CGFloat(sections.count) * (Self.titleHeight + Self.spacing) + CGFloat(rows) * (Self.rowHeight + Self.spacing)
		if let pid = ui.expanded, sections.contains(where: { $0.items.contains { $0.pid == pid } }) { height += Self.detailsHeight }
		return min(max(height + 10, 90), Self.maxListHeight)
	}

	var body: some View {
		let sections = sections
		VStack(spacing: 0) {
			header
			searchField.padding(.horizontal, 14).padding(.bottom, 10)
			Divider().padding(.horizontal, 14)
			ScrollView {
				LazyVStack(spacing: Self.spacing) {
					ForEach(sections) { section in
						SectionTitle(text: section.title)
						ForEach(section.items) { ProcessRow(item: $0) }
					}
				}
				.padding(.horizontal, 14)
				.padding(.bottom, 10)
			}
			.scrollIndicators(.never)
			.scrollEdgeEffectStyle(.soft, for: .vertical)
			.frame(height: height(of: sections))
			.overlay {
				if sections.isEmpty { Text(L("Nothing found")).foregroundStyle(.secondary) }
			}
		}
	}

	private var header: some View {
		HStack(spacing: 4) {
			IconButton(symbol: "macwindow", help: L("Applications"), isOn: ui.tab == .apps) { ui.tab = .apps }
			IconButton(symbol: "square.stack.3d.up", help: L("Background"), isOn: ui.tab == .background) { ui.tab = .background }
			Text(summary)
				.font(.system(size: 12, weight: .medium))
				.foregroundStyle(.secondary)
				.lineLimit(1)
				.frame(maxWidth: .infinity)
			IconButton(symbol: store.paused ? "play.fill" : "pause.fill",
			           help: L(store.paused ? "Resume" : "Pause all limits"), isOn: store.paused) { store.togglePause() }
				.disabled(store.limits.isEmpty)
				.opacity(store.limits.isEmpty ? 0.35 : 1)
			IconButton(symbol: "gearshape.fill", help: L("Preferences")) { ui.showsSettings = true }
		}
		.padding(.horizontal, 14)
		.padding(.vertical, 12)
	}

	private var summary: String {
		if store.limits.isEmpty { return L("No limits set") }
		return String(format: L(store.paused ? "Paused: %d" : "Limited: %d"), store.limits.count)
	}

	private var searchField: some View {
		HStack(spacing: 6) {
			Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
			TextField(L("Search"), text: $ui.search).textFieldStyle(.plain)
			if !ui.search.isEmpty {
				Button { ui.search = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
					.buttonStyle(.plain)
					.accessibilityLabel(L("Clear"))
			}
		}
		.font(.system(size: 13))
		.padding(.horizontal, 10)
		.frame(height: 30)
		.background(.primary.opacity(0.07), in: .capsule)
	}
}

// MARK: - Row

struct ProcessRow: View {
	let item: ProcessItem
	@EnvironmentObject private var store: ProcessStore
	@EnvironmentObject private var ui: PanelState
	@ViewState private var hovering = false
	/// Slider position during a drag; the limit is applied on release
	@ViewState private var dragPosition: Double?

	private var limit: Double? {
		if let dragPosition { return LimitScale.limit(at: dragPosition) }
		return store.limits[item.pid]
	}
	private var isDenied: Bool { store.denied.contains(item.pid) }
	private var isExpanded: Bool { ui.expanded == item.pid }

	var body: some View {
		VStack(spacing: 0) {
			mainLine.frame(height: ProcessListView.rowHeight)
			if isExpanded { details.frame(height: ProcessListView.detailsHeight, alignment: .top) }
		}
		.padding(.horizontal, 10)
		.background(.primary.opacity(isExpanded || limit != nil ? 0.09 : hovering ? 0.06 : 0), in: .rect(cornerRadius: 12))
		.clipped()
		.onHover { hovering = $0 }
	}

	private var mainLine: some View {
		let load = store.loads[item.pid]
		return HStack(spacing: 10) {
			HStack(spacing: 10) {
				LoadMeter(load: load ?? 0)
				Image(nsImage: item.icon).resizable().frame(width: 24, height: 24)
				VStack(alignment: .leading, spacing: 1) {
					Text(item.name).font(.system(size: 13, weight: .medium)).lineLimit(1).truncationMode(.tail)
					Text(isDenied ? L("No access") : load.map { String(format: "CPU %.1f%%", $0 * 100) } ?? "CPU —")
						.font(.system(size: 10).monospacedDigit())
						.foregroundStyle(.secondary)
				}
				.frame(maxWidth: .infinity, alignment: .leading)
			}
			.contentShape(.rect)
			.help(item.name)
			.onTapGesture { ui.expanded = isExpanded ? nil : item.pid }

			LimitSlider(position: dragPosition ?? LimitScale.position(of: store.limits[item.pid]),
			            isLimited: limit != nil, isPaused: store.paused, label: item.name, value: limitText) { position, finished in
				dragPosition = finished ? nil : position
				if finished { store.setLimit(LimitScale.limit(at: position), for: item) }
			}
			.frame(width: 140)
			.disabled(isDenied)
			.opacity(isDenied ? 0.35 : 1)

			Text(limitText)
				.font(.system(size: 12, weight: .medium).monospacedDigit())
				.foregroundStyle(limit == nil ? .secondary : .primary)
				.frame(width: 40, alignment: .trailing)

			Button { ui.expanded = isExpanded ? nil : item.pid } label: {
				Image(systemName: "chevron.down")
					.font(.system(size: 10, weight: .bold))
					.foregroundStyle(.secondary)
					.rotationEffect(.degrees(isExpanded ? 180 : 0))
					.frame(width: 16, height: 28)
					.contentShape(.rect)
			}
			.buttonStyle(.plain)
			.accessibilityLabel(L("Details"))
		}
	}

	private var limitText: String { limit.map(percent) ?? L("Off") }

	private var details: some View {
		HStack(spacing: 6) {
			Text(verbatim: "PID \(item.pid)")
				.font(.system(size: 11).monospacedDigit())
				.foregroundStyle(.secondary)
				.textSelection(.enabled)
			Spacer()
			ForEach([0.05, 0.1, 0.25, 0.5, 1], id: \.self) { value in
				preset(percent(value), value)
			}
			preset(L("Off"), nil)
		}
		.padding(.top, 4)
		.disabled(isDenied)
		.help(L("Hint_popover_string"))
	}

	private func preset(_ title: String, _ value: Double?) -> some View {
		let selected = store.limits[item.pid] == value
		return Button { store.setLimit(value, for: item) } label: {
			Text(title)
				.font(.system(size: 11, weight: .medium).monospacedDigit())
				.foregroundStyle(selected ? Color.white : .primary)
				.padding(.horizontal, 9)
				.frame(height: 24)
				.background(selected ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary.opacity(0.1)), in: .capsule)
				.contentShape(.capsule)
		}
		.buttonStyle(.plain)
	}
}

/// Current CPU load as a column of segments, on the same scale as the slider
struct LoadMeter: View {
	let load: Double
	private static let count = 8

	var body: some View {
		let lit = load < 0.005 ? 0 : max(1, Int((LimitScale.loadFraction(load) * Double(Self.count)).rounded()))
		VStack(spacing: 1.5) {
			ForEach((0..<Self.count).reversed(), id: \.self) { index in
				RoundedRectangle(cornerRadius: 1)
					.fill(index < lit ? color(index) : Color.primary.opacity(0.15))
					.frame(width: 9, height: 2)
			}
		}
		.animation(.smooth, value: lit)
		.accessibilityHidden(true)
	}

	private func color(_ index: Int) -> Color { index >= 6 ? .red : index >= 4 ? .orange : .green }
}

struct LimitSlider: View {
	let position: Double
	let isLimited: Bool
	let isPaused: Bool
	let label: String
	let value: String
	let onChange: (_ position: Double, _ finished: Bool) -> Void

	@Environment(\.isEnabled) private var isEnabled
	@ViewState private var hovering = false
	@ViewState private var dragging = false

	private static let knob: CGFloat = 14

	var body: some View {
		GeometryReader { geometry in
			let travel = geometry.size.width - Self.knob
			let x = travel * min(max(position, 0), 1)
			ZStack(alignment: .leading) {
				Capsule().fill(.primary.opacity(0.13)).frame(height: 4)
				Capsule().fill(fill).frame(width: x + Self.knob / 2, height: 4)
				Capsule().fill(.white)
					.shadow(color: .black.opacity(0.3), radius: 1.5, y: 0.5)
					.frame(width: Self.knob, height: Self.knob)
					.offset(x: x)
					.opacity(isLimited || hovering || dragging ? 1 : 0)
			}
			.frame(maxHeight: .infinity)
			.contentShape(.rect)
			.gesture(DragGesture(minimumDistance: 0)
				.onChanged { dragging = true; onChange(fraction($0, travel), false) }
				.onEnded { dragging = false; onChange(fraction($0, travel), true) })
		}
		.frame(height: 28)
		.onHover { hovering = $0 && isEnabled }
		.animation(.easeOut(duration: 0.12), value: hovering)
		.accessibilityElement()
		.accessibilityLabel(label)
		.accessibilityValue(value)
		.accessibilityAdjustableAction { direction in
			let step = direction == .increment ? 0.05 : -0.05
			onChange(min(max(position + step, 0), 1), true)
		}
	}

	private var fill: AnyShapeStyle {
		if !isLimited { return AnyShapeStyle(.primary.opacity(0.28)) }
		return isPaused ? AnyShapeStyle(.orange) : AnyShapeStyle(.tint)
	}

	private func fraction(_ drag: DragGesture.Value, _ travel: CGFloat) -> Double {
		min(max((drag.location.x - Self.knob / 2) / travel, 0), 1)
	}
}
