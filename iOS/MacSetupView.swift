import SwiftUI

/// Public release URLs are separate from the private creative-review site.
enum ReachDownloads {
    static let mac = URL(string: "https://timothynice.github.io/reach-remote/")!
    static let privacy = URL(string: "https://timothynice.github.io/reach-remote/privacy.html")!
    static let support = URL(string: "https://timothynice.github.io/reach-remote/#support")!
    static let selfHosting = URL(string: "https://github.com/timothynice/reach-remote/blob/main/Docs/SelfHosting.md")!
}

struct MacSetupView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var step = 0
    @AccessibilityFocusState private var headingFocused: Bool

    private let titles = ["Get Reach for Mac", "Install on your Mac", "Allow desktop access", "Find your Mac", "Pair securely"]
    private let symbols = ["arrow.down.circle", "folder", "hand.raised", "wifi", "lock.shield"]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    HStack(spacing: 6) {
                        ForEach(titles.indices, id: \.self) { index in
                            Capsule().fill(index <= step ? ReachHomeStyle.cyan : ReachHomeStyle.line).frame(height: 4)
                        }
                    }.accessibilityElement(children: .ignore).accessibilityLabel("Step \(step + 1) of \(titles.count)")
                    Image(systemName: symbols[step])
                        .font(.system(size: 48, weight: .light)).foregroundStyle(ReachHomeStyle.cyan)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 10) {
                        Text("STEP \(step + 1) OF \(titles.count)").font(.caption.weight(.medium)).tracking(1.5)
                            .foregroundStyle(ReachHomeStyle.faint)
                        Text(titles[step]).font(.largeTitle.weight(.semibold))
                            .accessibilityAddTraits(.isHeader).accessibilityFocused($headingFocused)
                            .accessibilityIdentifier("mac-setup-title")
                    }
                    instructions
                }
                .padding(26).frame(maxWidth: 620, alignment: .leading).frame(maxWidth: .infinity)
            }
            .scrollIndicators(.visible).scrollBounceBehavior(.basedOnSize)
            .background(ReachHomeStyle.background)
            .id(step)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                HStack(spacing: 12) {
                    if step > 0 {
                        Button { move(to: step - 1) } label: {
                            Image(systemName: "chevron.left").frame(minWidth: 44, minHeight: 48)
                        }.buttonStyle(.bordered).accessibilityLabel("Previous step").accessibilityIdentifier("mac-setup-back")
                    }
                    Button {
                        if step == titles.count - 1 { dismiss() }
                        else { move(to: step + 1) }
                    } label: {
                        Text(step == titles.count - 1 ? "Done" : "Next")
                            .font(.headline).frame(maxWidth: .infinity, minHeight: 48)
                    }.buttonStyle(.borderedProminent).accessibilityIdentifier("mac-setup-next")
                        .accessibilityHint(step == titles.count - 1 ? "Return to Your Macs to select your Mac and pair." : "Continue to the next setup step.")
                }
                .padding(.horizontal, 26).padding(.vertical, 12)
                .frame(maxWidth: 620).frame(maxWidth: .infinity).background(.regularMaterial)
            }
            .navigationTitle("Set up your Mac").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() }.accessibilityIdentifier("mac-setup-close") }
            }
        }
    }

    @ViewBuilder private var instructions: some View {
        switch step {
        case 0:
            paragraph("Reach works as a pair: this app on your iPhone or iPad, and the Reach companion on the Mac you want to control.")
            Link(destination: ReachDownloads.mac) {
                Label("Mac download page", systemImage: "arrow.up.right.square").frame(minHeight: 44)
            }.accessibilityIdentifier("mac-download-page")
            ShareLink(item: ReachDownloads.mac) {
                Label("Send download link to your Mac", systemImage: "square.and.arrow.up").frame(minHeight: 44)
            }.accessibilityIdentifier("mac-download-share")
            tip("On your Mac", "Open the shared link in your Mac’s browser and download Reach.dmg. The companion requires macOS 14 or later.", symbol: "display")
            paragraph("The Mac companion is downloaded directly, outside the Mac App Store. It is signed by Timothy Nice and notarized by Apple.")
        case 1:
            tip("1. Open the download", "On your Mac, open Reach.dmg from Downloads.", symbol: "arrow.down.circle")
            tip("2. Move to Applications", "Drag Reach into the Applications folder in the installer window.", symbol: "folder")
            tip("3. Open Reach", "Open Applications → Reach. Confirm Open if macOS asks, then look for Reach’s desktop-and-phone icon in the menu bar at the top of your screen.", symbol: "menubar.rectangle")
            paragraph("Reach lives in the menu bar. It doesn’t need a Dock icon or an open window to stay ready.")
        case 2:
            paragraph("In Reach’s Mac menu bar panel, use the permission buttons under Finish setting up. You can also find them in Reach Settings → General.")
            tip("Screen Recording", "Allows Reach to show your Mac’s screen on this device. macOS may call this Screen & System Audio Recording. Quit and reopen Reach if macOS asks.", symbol: "rectangle.on.rectangle")
            tip("Accessibility", "Allows your paired device to use the Mac’s mouse and keyboard. Turn on Reach in System Settings → Privacy & Security → Accessibility.", symbol: "cursorarrow")
            paragraph("Return to Reach’s menu bar panel and turn on Allow connections. Keep your Mac awake, logged in, and connected to the network.")
        case 3:
            tip("Use the same network", "Connect your iPhone or iPad to the same Wi-Fi network as your Mac. A Mac connected by Ethernet works too if both devices can reach each other.", symbol: "wifi")
            tip("Allow Local Network access", "When this device asks, allow Reach to find devices on your local network. If you previously declined, open Settings below and enable Local Network for Reach.", symbol: "network")
            Button {
                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
            } label: { Label("Open Reach settings", systemImage: "gearshape").frame(minHeight: 44) }.accessibilityIdentifier("mac-open-settings")
            paragraph("Your Mac appears under Your Macs on Reach’s home screen. Guest Wi-Fi and some VPNs can block discovery; try your main home network.")
        default:
            tip("1. Select your Mac", "Return to the home screen and tap your Mac’s name.", symbol: "display")
            tip("2. Compare both codes", "Check that the six-digit code on this device exactly matches the code in Reach’s Mac menu bar panel. Cancel if they differ.", symbol: "number")
            tip("3. Approve on both devices", "Tap Codes match here and Trust device on your Mac. Your desktop opens after both approvals. Reach remembers the pairing for next time.", symbol: "checkmark.shield")
            tip("Optional remote access", "Same-network use needs no account or server. To connect from another network, run your own relay and configure it on your Mac. You are responsible for hosting, bandwidth, and maintenance. Reach does not provide a hosted remote-access service.", symbol: "globe")
            Link("Self-hosting instructions", destination: ReachDownloads.selfHosting).frame(minHeight: 44)
        }
    }

    private func paragraph(_ text: String) -> some View {
        Text(text).font(.body).foregroundStyle(ReachHomeStyle.muted)
            .fixedSize(horizontal: false, vertical: true).lineSpacing(4)
    }

    private func tip(_ title: String, _ detail: String, symbol: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol).font(.system(size: 20)).foregroundStyle(ReachHomeStyle.cyan)
                .frame(width: 26).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 7) {
                Text(title).font(.headline).foregroundStyle(ReachHomeStyle.ink)
                paragraph(detail)
            }
        }.padding(18).frame(maxWidth: .infinity, alignment: .leading)
            .background(ReachHomeStyle.ink.opacity(0.035), in: RoundedRectangle(cornerRadius: 18))
            .accessibilityElement(children: .combine)
    }

    private func move(to index: Int) {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.15)) { step = index }
        headingFocused = true
    }
}
