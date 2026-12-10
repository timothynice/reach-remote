#if canImport(ReachKit)
import ReachKit
#endif
import SwiftUI

@main
struct ReachApp: App {
    @StateObject private var session = PhoneSession()
    var body: some Scene {
        WindowGroup { ReachRootView().environmentObject(session).tint(ReachStyle.accent) }
    }
}

enum ReachStyle {
    static let accent = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(red: 0.30, green: 0.64, blue: 1, alpha: 1) : UIColor(red: 0.10, green: 0.37, blue: 0.88, alpha: 1) })
}

struct ReachRootView: View {
    @EnvironmentObject private var model: PhoneSession
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        Group {
            if model.active {
                #if STUD0GEN
                GenerationView(client: model.services, disconnect: { model.disconnect() })
                #else
                RemoteDesktopView(model: model)
                #endif
            }
            else { DeviceListView(model: model) }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: model.active)
        .transaction { if reduceMotion { $0.animation = nil } }
        .sheet(isPresented: Binding(get: { model.peer.requiresApproval }, set: { _ in /* Pairing ends only through the explicit actions below. */ })) {
            PairingView(model: model).presentationDetents([.medium, .large]).interactiveDismissDisabled()
        }
        .onAppear { if scenePhase == .active { model.setForeground(true) } }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { model.setForeground(true) }
            else if phase == .background { model.setForeground(false) }
        }
    }
}

struct DeviceListView: View {
    @ObservedObject var model: PhoneSession
    @State private var showRemote = false
    @State private var confirmForget = false
    @State private var showSetupHelp = false
    @State private var showMacSetup = false
    @State private var forgetError: String?
    var body: some View {
        NavigationStack {
            GeometryReader { geometry in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        ReachHero()
                            .padding(.top, max(20, min(48, geometry.size.height * 0.06)))
                            .padding(.bottom, 30)
                        if model.savedMacs.isEmpty {
                            Button { showMacSetup = true } label: {
                                HStack(alignment: .top, spacing: 14) {
                                    Image(systemName: "desktopcomputer").font(.title2).foregroundStyle(ReachHomeStyle.cyan)
                                    VStack(alignment: .leading, spacing: 6) {
                                        Text("Start with your Mac").font(.headline).foregroundStyle(ReachHomeStyle.ink)
                                        Text("Get the Mac companion, install it, and pair in five simple steps.")
                                            .font(.subheadline).foregroundStyle(ReachHomeStyle.muted)
                                            .fixedSize(horizontal: false, vertical: true)
                                        Text("Set up your Mac →").font(.subheadline.weight(.semibold))
                                            .foregroundStyle(ReachHomeStyle.cyan).padding(.top, 6)
                                    }
                                    Spacer(minLength: 0)
                                }
                                .padding(20).frame(maxWidth: .infinity, alignment: .leading)
                                .background(ReachHomeStyle.cyan.opacity(0.08), in: RoundedRectangle(cornerRadius: 18))
                            }.buttonStyle(.plain).accessibilityIdentifier("mac-setup")
                                .padding(.bottom, 28)
                        }
                        nearbyDevices
                        if model.savedMacs.isEmpty && model.otherNearbyHosts.isEmpty {
                            Button {
                                if let relay = ReachRelayConfiguration.load() { model.connectRelay(url: relay.url, room: relay.room) }
                                else { showRemote = true }
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: "globe").font(.system(size: 17, weight: .light))
                                        .foregroundStyle(ReachHomeStyle.cyan)
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(ReachRelayConfiguration.load() == nil ? "Add a Mac from an invitation" : "Your Mac").font(.subheadline)
                                        Text("Connect securely").font(.caption).foregroundStyle(ReachHomeStyle.faint)
                                    }
                                        .foregroundStyle(ReachHomeStyle.muted)
                                    Spacer(minLength: 8)
                                    Image(systemName: "arrow.up.right").font(.system(size: 12, weight: .regular))
                                        .foregroundStyle(ReachHomeStyle.faint)
                                }
                                .padding(.vertical, 23).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain).padding(.top, 15)
                        }
                        Rectangle().fill(ReachHomeStyle.line).frame(height: 0.5)
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "lock").font(.system(size: 11, weight: .regular)).padding(.top, 2)
                            Text("End-to-end encrypted. Paired only with you.")
                                .font(.caption).fixedSize(horizontal: false, vertical: true)
                        }
                        .foregroundStyle(ReachHomeStyle.faint).padding(.top, 23)
                    }
                    .padding(.horizontal, 26).padding(.bottom, 36)
                    .frame(maxWidth: 620).frame(maxWidth: .infinity)
                    .background(alignment: .topTrailing) {
                        ReachHeroDotField().frame(height: 224).padding(.top, -18)
                    }
                }
            }
            .background(ReachHomeStyle.background)
            .navigationTitle("").navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("Add a Mac", systemImage: "plus") { showRemote = true }
                        Button("Set up your Mac", systemImage: "desktopcomputer") { showMacSetup = true }
                        Button("Connection help", systemImage: "questionmark.circle") { showSetupHelp = true }
                        Button("Forget trusted Macs", role: .destructive) { confirmForget = true }
                    } label: {
                        Image(systemName: "ellipsis").font(.system(size: 18, weight: .regular))
                            .foregroundStyle(ReachHomeStyle.muted).frame(width: 44, height: 44).contentShape(Rectangle())
                    }
                    .accessibilityLabel("Device options")
                }
            }
            .confirmationDialog("Forget trusted Macs?", isPresented: $confirmForget, titleVisibility: .visible) {
                Button("Forget trusted Macs", role: .destructive) {
                    do { try model.forgetMacs() }
                    catch { forgetError = "Some saved access could not be removed. Unlock your device and try again. Until removal succeeds, some Macs may still be trusted. To revoke this phone immediately, forget trusted devices on your Mac or turn off Allow connections there." }
                }
                Button("Cancel", role: .cancel) { }
            } message: {
                Text("Saved Macs and their connection setup will be removed from this device. Pairing codes must be compared again.")
            }
            .sheet(isPresented: $showRemote) { RemoteConnectionView(model: model) }
            .sheet(isPresented: $showSetupHelp) { ConnectionHelpView() }
            .sheet(isPresented: $showMacSetup) { MacSetupView() }
            .alert("Couldn’t forget all Macs", isPresented: Binding(get: { forgetError != nil }, set: { if !$0 { forgetError = nil } })) {
                Button("OK", role: .cancel) { forgetError = nil }
            } message: { Text(forgetError ?? "") }
        }
    }

    private var nearbyDevices: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Text("YOUR MACS").font(.caption2.weight(.medium)).tracking(1.6)
                    .foregroundStyle(ReachHomeStyle.faint)
                Spacer()
                if model.savedMacs.isEmpty && model.otherNearbyHosts.isEmpty {
                    ProgressView().controlSize(.mini).tint(ReachHomeStyle.cyan)
                        .accessibilityLabel("Discovering nearby Macs")
                }
            }.padding(.bottom, 17)
            Rectangle().fill(ReachHomeStyle.line).frame(height: 0.5)
            ForEach(model.savedMacs) { mac in
                Button { model.connect(mac) } label: {
                    deviceRow(name: mac.name)
                }
                .buttonStyle(.plain).accessibilityIdentifier("saved-mac-\(mac.id)")
                .accessibilityLabel("Connect to \(mac.name)")
                .accessibilityHint("Reach automatically chooses a secure connection.")
                Rectangle().fill(ReachHomeStyle.line).frame(height: 0.5)
            }
            ForEach(model.otherNearbyHosts) { host in
                Button { model.connect(host) } label: { deviceRow(name: host.name, detail: "Ready to pair") }
                    .buttonStyle(.plain).accessibilityIdentifier("host-\(host.id)")
                    .accessibilityLabel("Connect to \(host.name)")
                    .accessibilityHint("Compare pairing codes on both devices if this is your first connection.")
                Rectangle().fill(ReachHomeStyle.line).frame(height: 0.5)
            }
            if model.savedMacs.isEmpty && model.otherNearbyHosts.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Looking for your Mac").font(.subheadline.weight(.medium)).foregroundStyle(ReachHomeStyle.ink)
                    Text("Install the Reach Mac companion, open it from Applications, and turn on Allow connections. Use the same network for your first connection.")
                        .font(.subheadline).foregroundStyle(ReachHomeStyle.muted)
                        .fixedSize(horizontal: false, vertical: true).lineSpacing(3)
                    Button { showSetupHelp = true } label: {
                        Label("Connection help", systemImage: "questionmark.circle")
                            .font(.subheadline).frame(minHeight: 44).contentShape(Rectangle())
                    }.padding(.top, 8).foregroundStyle(ReachHomeStyle.cyan)
                }.padding(.vertical, 24).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
    private func deviceRow(name: String, detail: String? = nil) -> some View {
        HStack(spacing: 16) {
            ReachMonitorOutline().stroke(style: StrokeStyle(lineWidth: 1, lineCap: .round, lineJoin: .round)).frame(width: 26, height: 26)
                .foregroundStyle(ReachHomeStyle.muted).frame(width: 34)
            VStack(alignment: .leading, spacing: 5) {
                Text(name).font(.body.weight(.medium)).foregroundStyle(ReachHomeStyle.ink)
                    .lineLimit(2).multilineTextAlignment(.leading)
                if let detail { Text(detail).font(.caption).foregroundStyle(ReachHomeStyle.faint) }
            }
            Spacer(minLength: 8)
            Image(systemName: "arrow.up.right").font(.system(size: 13, weight: .regular)).foregroundStyle(ReachHomeStyle.faint)
        }.padding(.vertical, 22).contentShape(Rectangle())
    }

}

struct PairingView: View {
    @ObservedObject var model: PhoneSession
    @Environment(\.dynamicTypeSize) private var typeSize
    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                Image(systemName: "lock.shield").font(.system(size: 36, weight: .light)).foregroundStyle(ReachStyle.accent).accessibilityHidden(true)
                Text("Make a secure connection").font(.title2.weight(.semibold)).accessibilityAddTraits(.isHeader)
                Text("Check that this code matches the code on your Mac. Approve only if both are identical.").font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                Text(model.peer.pairingCode ?? "••••••")
                    .font(.system(size: 36, weight: .medium, design: .monospaced)).tracking(5)
                    .minimumScaleFactor(0.6).lineLimit(1)
                    .accessibilityLabel("Pairing code")
                    .accessibilityValue(model.peer.pairingCode?.map(String.init).joined(separator: " ") ?? "Waiting")
                    .accessibilityIdentifier("pairing-code")
                if typeSize.isAccessibilitySize {
                    VStack(spacing: 12) { pairingActions }
                } else {
                    HStack(spacing: 16) { pairingActions }
                }
            }.padding(30).frame(maxWidth: 540).frame(maxWidth: .infinity)
        }.scrollBounceBehavior(.basedOnSize)
    }
    @ViewBuilder private var pairingActions: some View {
        Button(role: .cancel) { model.peer.rejectPairing(); model.disconnect() } label: {
            Text("Cancel").frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
        }.buttonStyle(.bordered)
        Button { model.peer.approvePairing() } label: {
            Text("Codes match").frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
        }.buttonStyle(.borderedProminent)
    }
}

private struct ConnectionHelpView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var showMacSetup = false
    var body: some View {
        NavigationStack {
            List {
                Section("New to Reach?") {
                    Button("Get, install, and pair the Mac companion") { showMacSetup = true }
                    Text("Requires Reach on both your iPhone or iPad and your Mac (macOS 14 or later).")
                }
                Section("Pair once") {
                    Label("Open Reach on your Mac and allow connections. Keep your Mac awake.", systemImage: "display")
                    Label("For first pairing, use the same Wi-Fi network and allow Local Network access on your iPhone or iPad. Guest networks may prevent discovery.", systemImage: "wifi")
                    Text("Select your Mac, compare the six-digit codes on both devices, and approve only if they match. Reach saves your Mac and its configured remote access securely.")
                }
                Section("Optional remote access") {
                    Text("Your saved Mac stays in the list when you leave home. Select it as usual: Reach tries a local connection first and can use a relay configured on your Mac when needed.")
                    Text("Reach does not provide a hosted remote-access service. Connecting from another network requires a relay you operate, with hosting, bandwidth, and maintenance at your expense. Configure it on your Mac first. For first pairing away from home, choose Device options → Add a Mac and paste your Mac’s private invitation.")
                    Link("Self-hosting instructions", destination: ReachDownloads.selfHosting)
                }
                Section("If you can’t connect") {
                    Text("Make sure your Mac is awake, Reach is running, and Allow connections is on. Screen Recording shares the desktop; Accessibility enables mouse and keyboard control. After granting Screen Recording, reopen Reach if macOS asks.")
                    Text("For nearby discovery, allow Local Network access on this device. Internet connections also require remote access configured on the Mac and an available relay.")
                    Button {
                        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                    } label: { Text("Open Settings").frame(minHeight: 44).contentShape(Rectangle()) }
                }
                Section("iPhone and iPad") {
                    Text("Reach supports both portrait and landscape. On iPad, you can also resize the app or use it alongside another app; the desktop viewport follows the available space. Pinch to zoom and use Fit width or Fit height for your current layout.")
                }
                Section("While connected") {
                    Text("Open Session options → Help for gestures, keyboard controls, scrolling, and monitor switching.")
                }
                Section("Support and privacy") {
                    Link("Reach support", destination: ReachDownloads.support)
                    Link("Privacy policy", destination: ReachDownloads.privacy)
                }
            }
            .sheet(isPresented: $showMacSetup) { MacSetupView() }
            .navigationTitle("Connection help").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}
