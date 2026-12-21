// FineTune/Views/Settings/Tabs/GeneralTab.swift
import SwiftUI

@MainActor
struct GeneralTab: View {
    @Bindable var settings: SettingsManager
    let onResetAll: () -> Void

    @State private var showResetConfirmation = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                generalSection
                menuBarSection
                dataSection
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.never)
        .confirmationDialog(
            "Reset all settings?",
            isPresented: $showResetConfirmation,
            titleVisibility: .visible
        ) {
            Button("Reset", role: .destructive) { onResetAll() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This cannot be undone.")
        }
    }

    // MARK: - General

    private var generalSection: some View {
        SettingsSection(String(localized: "General")) {
            SettingsRow(
                String(localized: "Launch at Login"),
                description: String(localized: "Start FineTune when you log in")
            ) {
                Toggle("", isOn: $settings.appSettings.launchAtLogin)
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .labelsHidden()
            }
            SettingsRowDivider()
            SettingsRow(
                String(localized: "Theme"),
                description: String(localized: "Match macOS, or lock to Light or Dark")
            ) {
                ThemeTilePicker(selection: $settings.appSettings.appearance)
            }
            SettingsRowDivider()
            SettingsRow(
                String(localized: "Device Disconnect Alerts"),
                description: String(localized: "Show notification when an audio device disconnects")
            ) {
                Toggle("", isOn: $settings.appSettings.showDeviceDisconnectAlerts)
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .labelsHidden()
            }
            SettingsRowDivider()
            SettingsRow(
                String(localized: "Low Battery Alerts"),
                description: String(localized: "Show a notification when connected headphones reach 20% or lower")
            ) {
                Toggle("", isOn: $settings.appSettings.showLowBatteryAlerts)
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .labelsHidden()
            }
        }
    }

    // MARK: - Menu Bar

    private var menuBarSection: some View {
        SettingsSection(String(localized: "Menu Bar")) {
            SettingsRow(
                String(localized: "Icon Style"),
                description: String(localized: "How FineTune appears in your menu bar. Device follows the current output and switches between Mac and headphone icons.")
            ) {
                IconStyleSegmentedControl(selection: $settings.appSettings.menuBarIconStyle)
            }
            SettingsRowDivider()
            SettingsRow(
                String(localized: "Popup Size"),
                description: String(localized: "Smaller fits more on screen; larger leaves more breathing room.")
            ) {
                PopupSizeTilePicker(selection: $settings.appSettings.popupSize)
            }
        }
    }

    // MARK: - Data

    private var dataSection: some View {
        SettingsSection(String(localized: "Data")) {
            SettingsRow(
                String(localized: "Reset All Settings"),
                description: String(localized: "Clear all volumes, EQ, and device routings")
            ) {
                Button(role: .destructive) {
                    showResetConfirmation = true
                } label: {
                    Text("Reset")
                }
                .buttonStyle(.bordered)
                .tint(.red)
                .controlSize(.small)
            }
        }
    }
}
