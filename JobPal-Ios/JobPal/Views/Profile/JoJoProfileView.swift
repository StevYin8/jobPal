import SwiftUI

/// 本地求职记录的个人页。资料编辑与日常工具不以账号状态为前提。
struct JoJoProfileView: View {
    @EnvironmentObject private var dataManager: DataManager
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ObservedObject private var profile = UserProfileManager.shared
    @State private var showingEditor = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                TrackerHeader(title: LocalizedStrings.profileTitle.localized) {
                    TrackerIconButton(symbol: "square.and.pencil", title: "jojo.profile.edit".localized) { showingEditor = true }
                        .accessibilityIdentifier("tracker.profile.edit")
                }
                profileHeader

                TrackerSectionHeading(title: "profile.tools".localized) {}
                    .padding(.top, 20).padding(.bottom, 4)
                VStack(spacing: 0) {
                NavigationLink {
                    SubscriptionUpgradeView()
                } label: {
                    TrackerRow(title: "pro.title".localized, symbol: "sparkles",
                               value: (dataManager.isSubscriptionActive ? "pro.profile.active" : "pro.profile.free").localized,
                               height: 48)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("tracker.profile.pro")
                NavigationLink {
                    ResumeManagementView().environmentObject(dataManager)
                } label: {
                    TrackerRow(title: LocalizedStrings.profileResumeManagement.localized, symbol: "doc.text",
                               value: dataManager.resumes.count.formatted(), height: 48)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("tracker.profile.resumes")
                NavigationLink {
                    JobArchiveView().environmentObject(dataManager)
                } label: {
                    profileLabel("profile.job.archive.tool".localized, "archivebox")
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("tracker.profile.archive")
                if TrackerFeatureFlags.releaseCAdvancedOrganization {
                    NavigationLink {
                        WorkflowManagementView().environmentObject(dataManager)
                    } label: {
                        profileLabel("workflow.title".localized, "list.bullet.rectangle")
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("tracker.profile.workflows")
                }

                }
                .padding(.horizontal, 11)
                .modifier(TrackerPaper())
                TrackerSectionHeading(title: LocalizedStrings.profileSettings.localized) {}
                    .padding(.top, 20).padding(.bottom, 4)
                VStack(spacing: 0) {
                NavigationLink {
                    DataImportExportView().environmentObject(dataManager)
                } label: {
                    profileLabel("jojo.profile.backup".localized, "externaldrive")
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("tracker.profile.backup")
                if TrackerFeatureFlags.emailConnections {
                    NavigationLink {
                        MailConnectionsView().environmentObject(dataManager)
                    } label: {
                        profileLabel("mail.connections.title".localized, "envelope")
                    }
                    .buttonStyle(.plain)
                }
                NavigationLink {
                    LanguageSettingsView().environmentObject(LanguageManager.shared)
                } label: {
                    profileLabel(LocalizedStrings.profileLanguageSettings.localized, "globe")
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("tracker.profile.language")
                NavigationLink {
                    AppearanceSettingsView().environmentObject(ThemeManager.shared)
                } label: {
                    profileLabel(LocalizedStrings.appearanceSettings.localized, "circle.lefthalf.filled")
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("tracker.profile.appearance")
                NavigationLink {
                    AboutUsView()
                } label: {
                    profileLabel(LocalizedStrings.profileAboutUs.localized, "info.circle")
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("tracker.profile.about")
                }
                .padding(.horizontal, 11)
                .modifier(TrackerPaper())
            }
            .padding(.horizontal, TrackerLayout.inset)
            .padding(.bottom, 16)
        }
        .background(TrackerLayout.canvas)
        .navigationTitle(LocalizedStrings.profileTitle.localized)
        .navigationBarTitleDisplayMode(.large)
        .sheet(isPresented: $showingEditor) {
            NavigationView { LocalProfileEditor() }
        }
    }
    private var profileHeader: some View {
        NavigationLink {
            JobIntentionEditView()
        } label: {
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
                : AnyLayout(HStackLayout(alignment: .center, spacing: 12))
            layout {
                VStack(alignment: .leading, spacing: 6) {
                    Text("job.intention.card.title".localized)
                        .font(.caption.weight(.bold)).foregroundStyle(TrackerLayout.blue)
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .background(TrackerLayout.panel, in: RoundedRectangle(cornerRadius: 8))
                    Text(profile.displayName).font(.title.bold()).foregroundStyle(TrackerLayout.ink)
                    Text(profileSubtitle).font(.footnote).foregroundStyle(TrackerLayout.label)
                    Label("tracker.design.intention.view".localized, systemImage: "chevron.right")
                        .font(.footnote.weight(.semibold)).foregroundStyle(TrackerLayout.blue)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if let data = profile.avatarData {
                    TrackerProfileAvatar(data: data, size: 80)
                } else {
                    JoJoIllustration(pose: .search, size: 120)
                }
            }
            .padding(16)
            .frame(minHeight: 164)
            .background {
                RoundedRectangle(cornerRadius: 24)
                    .fill(LinearGradient(colors: [TrackerLayout.paper, TrackerLayout.panel.opacity(0.66)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
            }
            .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(TrackerLayout.divider))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("tracker.profile.intention")
    }

    private var profileSubtitle: String {
        if let intention = profile.jobIntention, intention.isValid {
            return ([intention.position] + intention.workCities).joined(separator: " · ")
        }
        return profile.userTitle.isEmpty ? "jojo.profile.subtitle".localized : profile.userTitle
    }

    private func profileLabel(_ title: String, _ icon: String) -> some View {
        TrackerRow(title: title, symbol: icon, height: 48)
    }

}

private struct LocalProfileEditor: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var profile = UserProfileManager.shared
    @State private var name: String
    @State private var headline: String
    @State private var showingDiscardConfirmation = false

    init() {
        _name = State(initialValue: UserProfileManager.shared.userName)
        _headline = State(initialValue: UserProfileManager.shared.userTitle)
    }

    private var hasChanges: Bool {
        name != profile.userName || headline != profile.userTitle
    }

    var body: some View {
        Form {
            Section {
                TextField("jojo.profile.name".localized, text: $name)
                    .textContentType(.nickname)
                    .accessibilityIdentifier("tracker.profile.name")
                TextField("jojo.profile.headline".localized, text: $headline)
                    .accessibilityIdentifier("tracker.profile.headline")
            } footer: {
                Text("jojo.profile.local".localized)
            }
        }
        .navigationTitle("jojo.profile.edit".localized)
        .navigationBarTitleDisplayMode(.inline)
        .interactiveDismissDisabled(hasChanges)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("common.cancel".localized) {
                    if hasChanges { showingDiscardConfirmation = true }
                    else { dismiss() }
                }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("profile.save.button".localized) {
                    profile.updateProfile(
                        name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                        title: headline.trimmingCharacters(in: .whitespacesAndNewlines)
                    )
                    dismiss()
                }
                .accessibilityIdentifier("tracker.profile.save")
            }
        }
        .confirmationDialog("jojo.profile.discard".localized, isPresented: $showingDiscardConfirmation) {
            Button("jojo.profile.discard.confirm".localized, role: .destructive) { dismiss() }
            Button("common.cancel".localized, role: .cancel) { }
        }
    }
}
