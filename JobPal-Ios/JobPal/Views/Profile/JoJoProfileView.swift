import SwiftUI

/// 本地求职记录的个人页。资料编辑与日常工具不以账号状态为前提。
struct JoJoProfileView: View {
    @EnvironmentObject private var dataManager: DataManager
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ObservedObject private var profile = UserProfileManager.shared
    @State private var showingEditor = false

    var body: some View {
        List {
            Section {
                profileHeader.padding(.vertical, 8)
                Button {
                    showingEditor = true
                } label: {
                    Label("jojo.profile.edit".localized, systemImage: "person.crop.circle")
                }
                .accessibilityIdentifier("tracker.profile.edit")
                NavigationLink {
                    JobIntentionEditView()
                } label: {
                    Label("job.intention.card.title".localized, systemImage: "location.magnifyingglass")
                }
                .accessibilityIdentifier("tracker.profile.intention")
            }

            Section {
                NavigationLink {
                    ResumeManagementView().environmentObject(dataManager)
                } label: {
                    Label(LocalizedStrings.profileResumeManagement.localized, systemImage: "doc.text")
                }
                .accessibilityIdentifier("tracker.profile.resumes")
                NavigationLink {
                    JobArchiveView().environmentObject(dataManager)
                } label: {
                    Label("profile.job.archive.tool".localized, systemImage: "archivebox")
                }
                .accessibilityIdentifier("tracker.profile.archive")
                if TrackerFeatureFlags.releaseCAdvancedOrganization {
                    NavigationLink {
                        WorkflowManagementView().environmentObject(dataManager)
                    } label: {
                        Label {
                            Text("workflow.title".localized)
                                .fixedSize(horizontal: false, vertical: true)
                        } icon: {
                            Image(systemName: "list.bullet.rectangle")
                        }
                        .font(.body)
                    }
                }
            } header: {
                Text("profile.tools".localized)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.secondaryText)
            }

            Section {
                NavigationLink {
                    DataImportExportView().environmentObject(dataManager)
                } label: {
                    Label("jojo.profile.backup".localized, systemImage: "externaldrive")
                }
                .accessibilityIdentifier("tracker.profile.backup")
                if TrackerFeatureFlags.emailConnections {
                    NavigationLink {
                        MailConnectionsView().environmentObject(dataManager)
                    } label: {
                        Label {
                            Text("mail.connections.title".localized)
                                .fixedSize(horizontal: false, vertical: true)
                        } icon: {
                            Image(systemName: "envelope")
                        }
                        .font(.body)
                    }
                }
                NavigationLink {
                    LanguageSettingsView().environmentObject(LanguageManager.shared)
                } label: {
                    Label(LocalizedStrings.profileLanguageSettings.localized, systemImage: "globe")
                }
                .accessibilityIdentifier("tracker.profile.language")
                NavigationLink {
                    AppearanceSettingsView().environmentObject(ThemeManager.shared)
                } label: {
                    Label(LocalizedStrings.appearanceSettings.localized, systemImage: "circle.lefthalf.filled")
                }
                .accessibilityIdentifier("tracker.profile.appearance")
                NavigationLink {
                    AboutUsView()
                } label: {
                    Label(LocalizedStrings.profileAboutUs.localized, systemImage: "info.circle")
                }
            } header: {
                Text(LocalizedStrings.profileSettings.localized)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Color.background)
        .navigationTitle(LocalizedStrings.profileTitle.localized)
        .navigationBarTitleDisplayMode(.large)
        .sheet(isPresented: $showingEditor) {
            NavigationView { LocalProfileEditor() }
        }
    }
    private var profileHeader: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 12))
        return layout {
            JoJoIllustration(pose: .welcome, size: 64)
            VStack(alignment: .leading, spacing: 6) {
                Text(profile.displayName).font(.title2.bold()).foregroundStyle(Color.primaryText)
                Text(profile.userTitle.isEmpty ? "jojo.profile.subtitle".localized : profile.userTitle)
                    .font(.subheadline).foregroundStyle(Color.secondaryText)
            }
        }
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
