import AppKit
import SwiftUI

/// 关于与隐私：版本信息、离线数据库归属、本地优先原则与可折叠的外部接口清单。
struct AboutSettingsView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var copiedVersion = false
    @State private var showsExternalServices = false
    @State private var servicesHovered = false

    private var reveal: Animation? { reduceMotion ? nil : .smooth(duration: 0.25) }

    var body: some View {
        SettingsPage {
            headerCard

            SettingsGroup(title: String(localized: "Privacy & Data"), systemImage: "lock.shield") {
                SettingsRow(title: String(localized: "Local-first")) {
                    summaryValue(String(localized: "No accounts, telemetry, tracking, or cloud sync"))
                }
                SettingsDivider()
                SettingsRow(title: String(localized: "Stored on this Mac")) {
                    summaryValue(String(localized: "Exit history and network cache stay on this Mac"))
                }
                SettingsDivider()
                SettingsRow(title: String(localized: "Location notice")) {
                    summaryValue(String(localized: "GeoIP and proxy detection are approximate estimates"))
                }
            }

            SettingsGroup(title: String(localized: "External Services"), systemImage: "network") {
                Button {
                    withAnimation(reveal) { showsExternalServices.toggle() }
                } label: {
                    HStack(spacing: 12) {
                        Text(String(localized: "Direct requests to public endpoints, no relay servers"))
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 12)
                        HStack(spacing: 6) {
                            Text(String(localized: "6 categories"))
                                .font(.callout)
                                .foregroundStyle(.secondary)
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .rotationEffect(.degrees(showsExternalServices ? 90 : 0))
                                .foregroundStyle(showsExternalServices ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .frame(minHeight: 38)
                    .background(Color.primary.opacity(servicesHovered ? 0.03 : 0))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .onHover { hovering in
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.12)) { servicesHovered = hovering }
                }
                .accessibilityIdentifier("settings.about.externalServices")

                if showsExternalServices {
                    VStack(spacing: 0) {
                        ForEach(Self.externalServices, id: \.0) { role, endpoints in
                            SettingsDivider()
                            HStack(spacing: 12) {
                                Text(role)
                                    .font(.callout)
                                    .foregroundStyle(.secondary)
                                Spacer(minLength: 12)
                                Text(endpoints)
                                    .font(.caption.monospaced())
                                    .foregroundStyle(.primary.opacity(0.85))
                                    .lineLimit(1)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .frame(minHeight: 32)
                        }
                    }
                    .background(Color.primary.opacity(0.02))
                    .transition(.settingsReveal)
                }
            }
        }
    }

    // MARK: 顶部信息卡

    private var headerCard: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 8) {
                        Text("Prism")
                            .font(.title3.weight(.semibold))
                        Button(action: copyVersion) {
                            HStack(spacing: 4) {
                                Text(copiedVersion
                                     ? String(localized: "Copied")
                                     : "v\(Self.appVersion) (\(Self.buildNumber))")
                                    .monospacedDigit()
                                Image(systemName: copiedVersion ? "checkmark" : "doc.on.doc")
                                    .font(.system(size: 9, weight: .semibold))
                                    .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
                            }
                            .tagCapsule(
                                foreground: copiedVersion ? AnyShapeStyle(StatusPalette.online) : AnyShapeStyle(.secondary),
                                background: Color.primary.opacity(0.06)
                            )
                        }
                        .buttonStyle(.plain)
                        .help(String(localized: "Copy version"))
                        .accessibilityIdentifier("settings.about.version")
                    }
                    Text(String(localized: "Native macOS Network Exit & GeoIP Monitor"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 12)

                Button(String(localized: "Open Diagnostics")) {
                    environment.showDashboard(.diagnostics)
                }
                .controlSize(.small)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)

            SettingsDivider()

            HStack(spacing: 12) {
                HStack(spacing: 8) {
                    Text(String(localized: "Offline country database"))
                    Text(OfflineCountryLookup.attribution)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 12)
                HStack(spacing: 8) {
                    Text(OfflineCountryLookup.datasetDate)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                    Link("DB-IP", destination: OfflineCountryLookup.sourceURL)
                        .font(.caption)
                    Text("·")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                    Link("CC BY 4.0", destination: OfflineCountryLookup.licenseURL)
                        .font(.caption)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .frame(minHeight: 36)
        }
        .background(SettingsCardBackground())
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func summaryValue(_ text: String) -> some View {
        Text(text)
            .font(.callout)
            .foregroundStyle(.secondary)
            .lineLimit(1)
    }

    private func copyVersion() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString("Prism \(Self.appVersion) (\(Self.buildNumber))", forType: .string)
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.15)) { copiedVersion = true }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.4))
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) { copiedVersion = false }
        }
    }

    private static var externalServices: [(String, String)] {
        [
            (String(localized: "Public exit"), "ipify.org"),
            (String(localized: "Domestic probe"), "myip.ipip.net"),
            (String(localized: "Geolocation"), "ipwho.is · ip.guide · ip.sb · ipip.net"),
            (String(localized: "Risk classification"), "ipapi.is"),
            (String(localized: "Latency test"), "Baidu · Google · Gemini · ChatGPT"),
            (String(localized: "WebRTC probe"), "Cloudflare STUN · Google STUN")
        ]
    }

    static var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—"
    }

    static var buildNumber: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "—"
    }
}
