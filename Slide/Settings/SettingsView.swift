import ServiceManagement
import SwiftUI

struct SettingsView: View {
    @AppStorage(PrefKey.showValue) private var showValue = PrefDefault.showValue
    @AppStorage(PrefKey.clickDrag) private var clickDrag = PrefDefault.clickDrag
    @AppStorage(PrefKey.minimize) private var minimize = PrefDefault.minimize
    @AppStorage(PrefKey.minimizeAfter) private var minimizeAfter = PrefDefault.minimizeAfter
    @AppStorage(PrefKey.contrast) private var contrast = PrefDefault.contrast
    @AppStorage(PrefKey.bordered) private var bordered = PrefDefault.bordered
    @AppStorage(PrefKey.size) private var size = PrefDefault.size
    @AppStorage(PrefKey.brightnessHUD) private var brightnessHUD = PrefDefault.brightnessHUD

    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    private let access = AccessibilityMonitor.shared

    var body: some View {
        Form {
            Section {
                Toggle("Launch at login", isOn: Binding(get: { launchAtLogin }, set: setLaunchAtLogin))
                Toggle("Brightness HUD", isOn: $brightnessHUD)
            }
            Section("Pill") {
                Toggle("Show value", isOn: $showValue)
                Toggle("Click & drag", isOn: $clickDrag)
                Toggle("Bordered", isOn: $bordered)
                Slider(value: Binding(get: { Double(contrast) }, set: { contrast = Int($0.rounded()) }), in: 1...5, step: 1) {
                    Text("Contrast")
                }
                Slider(value: $size, in: 0.8...1.6, step: 0.05) { Text("Size") }
                Toggle("Minimize", isOn: $minimize)
                Stepper("After \(minimizeAfter) changes", value: $minimizeAfter, in: 1...20)
                    .disabled(!minimize)
            }
            Section("Accessibility") {
                LabeledContent("Status") {
                    Text(access.isTrusted ? "Granted" : "Not granted")
                        .foregroundStyle(access.isTrusted ? Color.secondary : Color.red)
                }
                Button("Open Privacy & Security…") { AccessibilityMonitor.openSystemSettings() }
                Text("Slide needs Accessibility access to intercept the volume and brightness keys.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 420, height: 560)
        .onAppear { launchAtLogin = SMAppService.mainApp.status == .enabled }
        .task {
            while !Task.isCancelled {
                access.refresh()
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    private func setLaunchAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            // The toggle falls back to the real status below.
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }
}
