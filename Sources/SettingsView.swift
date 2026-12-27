// TameCPU, an unofficial fork of AppPolice
// Copyright (c) 2026 GrazySmash
// SPDX-License-Identifier: GPL-2.0-only

import SwiftUI

struct SettingsView: View {
	@EnvironmentObject private var store: ProcessStore
	@EnvironmentObject private var ui: PanelState

	var body: some View {
		VStack(spacing: 14) {
			HStack {
				IconButton(symbol: "chevron.left", help: L("Back")) { ui.showsSettings = false }
				Spacer()
				Text(L("Preferences")).font(.system(size: 13, weight: .semibold))
				Spacer()
				Color.clear.frame(width: 28, height: 28)
			}

			group {
				row(L("Sort by")) {
					Picker(L("Sort by"), selection: $store.sortKey) {
						Text(L("Name")).tag(SortKey.name)
						Text("PID").tag(SortKey.pid)
						Text("CPU").tag(SortKey.cpu)
					}
					.pickerStyle(.segmented).labelsHidden().fixedSize()
				}
				Divider()
				toggle(L("Reverse order"), Binding { !store.ascending } set: { store.ascending = !$0 })
				Divider()
				toggle(L("Show system processes"), $store.showSystem)
			}

			group {
				toggle(L("Restore limits when an app is relaunched"), $store.restoreLimits)
				Divider()
				toggle(L("Launch at login"), Binding { store.launchAtLogin } set: { store.setLaunchAtLogin($0) })
				if let error = store.loginError {
					Text(error).font(.system(size: 11)).foregroundStyle(.red).padding(.bottom, 8)
				}
			}

			Text(L("Hint_popover_string"))
				.font(.system(size: 11))
				.foregroundStyle(.secondary)
				.frame(maxWidth: .infinity, alignment: .leading)
				.fixedSize(horizontal: false, vertical: true)
				.padding(.horizontal, 4)

			HStack(spacing: 10) {
				Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 36, height: 36)
				VStack(alignment: .leading, spacing: 1) {
					Text("TameCPU \(info("CFBundleShortVersionString"))").font(.system(size: 12, weight: .semibold))
					Text(info("NSHumanReadableCopyright")).font(.system(size: 10)).foregroundStyle(.secondary)
					Text(L("Unofficial fork of AppPolice")).font(.system(size: 10)).foregroundStyle(.secondary)
				}
				Spacer()
				Button(L("Quit TameCPU")) { NSApp.terminate(nil) }.buttonStyle(.glass)
			}
		}
		.padding(14)
	}

	private func info(_ key: String) -> String { Bundle.main.object(forInfoDictionaryKey: key) as? String ?? "" }

	private func group(@ViewBuilder _ content: () -> some View) -> some View {
		VStack(alignment: .leading, spacing: 0, content: content)
			.padding(.horizontal, 12)
			.background(.primary.opacity(0.06), in: .rect(cornerRadius: 12))
	}

	private func row(_ title: String, @ViewBuilder _ control: () -> some View) -> some View {
		HStack {
			Text(title).font(.system(size: 13))
			Spacer()
			control()
		}
		.frame(minHeight: 38)
	}

	private func toggle(_ title: String, _ value: Binding<Bool>) -> some View {
		row(title) { Toggle(title, isOn: value).toggleStyle(.switch).controlSize(.small).labelsHidden() }
	}
}
