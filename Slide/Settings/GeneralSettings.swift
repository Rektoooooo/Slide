import ServiceManagement
import SwiftUI

/// The General tab: startup, keys, pill behaviour and the Accessibility permission.
struct GeneralSettings: View {
    @AppStorage(PrefKey.brightnessHUD) private var brightnessHUD = PrefDefault.brightnessHUD
    @AppStorage(PrefKey.paused) private var paused = PrefDefault.paused
    @AppStorage(PrefKey.clickDrag) private var clickDrag = PrefDefault.clickDrag
    @AppStorage(PrefKey.minimize) private var minimize = PrefDefault.minimize
    @AppStorage(PrefKey.minimizeAfter) private var minimizeAfter = PrefDefault.minimizeAfter
    @AppStorage(PrefKey.showMenuBarIcon) private var showMenuBarIcon = PrefDefault.showMenuBarIcon
    @AppStorage(PrefKey.scrollOnIcon) private var scrollOnIcon = PrefDefault.scrollOnIcon
    @AppStorage(PrefKey.haptics) private var haptics = PrefDefault.haptics

    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    private let access = AccessibilityMonitor.shared

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    }

    var body: some View {
        Form {
            Section {
                Toggle("Launch at login", isOn: Binding(get: { launchAtLogin }, set: setLaunchAtLogin))
                Toggle(isOn: $showMenuBarIcon) {
                    Text("Show in menu bar")
                    Text("When hidden, open Slide again from Spotlight or Finder to get back here.")
                }
                if showMenuBarIcon {
                    Toggle(isOn: $scrollOnIcon) {
                        Text("Scroll on the menu bar icon")
                        Text("Changes the volume; Option+Shift for fine steps.")
                    }
                }
            }

            Section("Keys") {
                Toggle(isOn: $brightnessHUD) {
                    Text("Brightness HUD")
                    Text("Show the pill for the brightness keys on the built-in display.")
                }
                Toggle(isOn: $paused) {
                    Text("Pause Slide")
                    Text("Hand the keys back to macOS and its own pop-ups.")
                }
            }

            Section("Pill") {
                Toggle(isOn: $clickDrag) {
                    Text("Click & drag")
                    Text("Drag along the pill to set the level.")
                }
                Toggle(isOn: $haptics) {
                    Text("Haptic feedback")
                    Text("A light bump on the trackpad at 0 % and 100 %.")
                }
                Toggle(isOn: $minimize) {
                    Text("Minimize")
                    Text("Shrink to a slim bar after several quick changes.")
                }
                if minimize {
                    Stepper("After \(minimizeAfter) changes", value: $minimizeAfter, in: 1...20)
                }
            }

            Section {
                LabeledContent("Accessibility") {
                    if access.isTrusted {
                        Label("Granted", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                    } else {
                        Label("Not granted", systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red)
                    }
                }
                if !access.isTrusted {
                    Button("Open Privacy & Security…") { AccessibilityMonitor.openSystemSettings() }
                }
            } header: {
                Text("Permissions")
            } footer: {
                Text("Slide needs Accessibility access to take over the volume and brightness keys.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                // The menu bar icon can be hidden, so quitting has to work from here too.
                LabeledContent {
                    HStack {
                        Button("Show Welcome") { OnboardingWindowController.shared.show(at: .welcome) }
                        Button("Quit Slide") { NSApp.terminate(nil) }
                    }
                } label: {
                    HStack(spacing: 8) {
                        Image(nsImage: NSApp.applicationIconImage)
                            .resizable()
                            .frame(width: 22, height: 22)
                        Text("Slide \(version)").foregroundStyle(.secondary)
                    }
                }
            }
        }
        .formStyle(.grouped)
        // The tab takes its natural height; the window sizes to it instead of scrolling.
        .scrollDisabled(true)
        .fixedSize(horizontal: false, vertical: true)
        .frame(width: 500)
        .animation(.smooth(duration: 0.25), value: minimize)
        .animation(.smooth(duration: 0.25), value: showMenuBarIcon)
        .animation(.smooth(duration: 0.25), value: access.isTrusted)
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
