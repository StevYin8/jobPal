import SwiftUI

struct AboutUsView: View {
    @Environment(\.openURL) private var openURL
    @State private var failedToOpen = false
    @State private var copiedEmail = false
    private let email = "contact@stevyin.com"
    private var appVersion: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—" }
    private var buildNumber: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "—" }

    var body: some View {
        List {
            Section {
                VStack(spacing: 12) {
                    JoJoIllustration(pose: .welcome, size: 112)
                    Text("JobPal").font(.title.bold())
                    Text("about.version".localized(with: appVersion, buildNumber))
                        .font(.subheadline).foregroundStyle(Color.secondaryText)
                    Text("jojo.about.description".localized).font(.body)
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity).padding(.vertical, 12)
            }
            Section("about.features.title".localized) {
                feature("list.bullet.clipboard", title: "jojo.about.tracking", detail: "jojo.about.tracking.detail")
                feature("calendar", title: "jojo.about.interviews", detail: "jojo.about.interviews.detail")
                feature("envelope", title: "mail.tab", detail: "jojo.about.mail.detail")
                feature("doc.text", title: "about.feature.resume", detail: "jojo.about.resume.detail")
                feature("chart.bar", title: "about.feature.analytics", detail: "jojo.about.analytics.detail")
                feature("externaldrive", title: "jojo.profile.backup", detail: "jojo.about.backup.detail")
            }
            Section {
                Button {
                    open("mailto:\(email)")
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Label("about.contact.email".localized, systemImage: "envelope")
                        Text(email).font(.subheadline).foregroundStyle(Color.secondaryText)
                    }
                    .frame(minHeight: 44)
                }
                .accessibilityIdentifier("tracker.about.email")
                Button {
                    UIPasteboard.general.string = email
                    copiedEmail = true
                } label: { Label("jojo.about.copy.email".localized, systemImage: "doc.on.doc") }
                .frame(minHeight: 44).accessibilityIdentifier("tracker.about.copyEmail")
                Button { open("https://www.xiaohongshu.com/user/profile/5f128dcf00000000010053d8") } label: {
                    LabeledContent("about.contact.xiaohongshu".localized, value: "StevYin")
                        .frame(minHeight: 44)
                }
                .accessibilityIdentifier("tracker.about.social")
            } header: { Text("about.contact.title".localized) } footer: { Text("about.copyright".localized) }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden).background(Color.background)
        .navigationTitle("about.title".localized)
        .navigationBarTitleDisplayMode(.inline)
        .alert("common.error".localized, isPresented: $failedToOpen) {
            Button("common.ok".localized, role: .cancel) {}
        } message: { Text("jojo.about.open.failed".localized) }
        .alert("about.contact.email".localized, isPresented: $copiedEmail) {
            Button("common.ok".localized, role: .cancel) {}
        } message: { Text("about.email.copied".localized(with: email)) }
    }

    private func feature(_ icon: String, title: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(title.localized, systemImage: icon).font(.headline)
            Text(detail.localized).font(.subheadline).foregroundStyle(Color.secondaryText)
        }
        .padding(.vertical, 4)
    }

    private func open(_ address: String) {
        guard let url = URL(string: address) else { failedToOpen = true; return }
        openURL(url) { accepted in if !accepted { failedToOpen = true } }
    }
}
