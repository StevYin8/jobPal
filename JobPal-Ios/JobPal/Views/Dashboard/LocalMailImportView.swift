import SwiftUI
import UniformTypeIdentifiers

struct LocalMailImportView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var dataManager: DataManager
    @ObservedObject private var manager = MailTrackingManager.shared
    let onSaved: (Bool) -> Void
    @State private var rawText = ""
    @State private var message: MailMessageEnvelope?
    @State private var selectingFile = false
    @State private var error: String?
    @State private var discarding = false

    var body: some View {
        NavigationStack {
            Form {
                MailStorageRecoverySection()
                Section {
                    Text("mail.local.explanation".localized).foregroundStyle(Color.secondaryText)
                    Button("mail.local.file".localized) { selectingFile = true }
                        .accessibilityIdentifier("tracker.mail.local.file")
                }
                if let message {
                    Section("mail.local.preview".localized) {
                        Text(message.sender).textSelection(.enabled)
                        Text(message.subject.isEmpty ? "mail.inbox.no.subject".localized : message.subject)
                            .font(.headline).accessibilityIdentifier("tracker.mail.local.subject")
                        Text(message.receivedAt.formatted(date: .abbreviated, time: .shortened))
                        Text((MailRuleEngine.classify(message).eventType ?? .note).displayName)
                        Text(message.bodyText.isEmpty ? "mail.inbox.no.body".localized : String(message.bodyText.prefix(40_000)))
                            .textSelection(.enabled)
                        if message.bodyText.count > 40_000 { Text("mail.local.preview.shortened".localized).font(.caption) }
                    }
                } else {
                    Section("mail.local.paste".localized) {
                        TextEditor(text: $rawText).frame(minHeight: 180)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                            .accessibilityIdentifier("tracker.mail.local.raw")
                        Button("mail.local.preview".localized) {
                            do { message = try LocalMailImport.parse(Data(rawText.utf8)) }
                            catch { self.error = error.localizedDescription }
                        }
                        .disabled(rawText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        .accessibilityIdentifier("tracker.mail.local.preview")
                    }
                }
            }
            .scrollContentBackground(.hidden).background(Color.background)
            .navigationTitle("mail.local.import".localized)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("common.cancel".localized) {
                        if message != nil || !rawText.isEmpty { discarding = true } else { dismiss() }
                    }.accessibilityIdentifier("tracker.mail.local.cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("mail.local.save".localized) {
                        guard let message else { return }
                        do {
                            let added = try manager.importLocalMessage(message, jobs: dataManager.jobs)
                            onSaved(added); dismiss()
                        } catch { self.error = "mail.local.error.save".localized }
                    }
                    .disabled(message == nil || manager.hasStorageReadFailure)
                    .accessibilityIdentifier("tracker.mail.local.save")
                }
            }
            .interactiveDismissDisabled(message != nil || !rawText.isEmpty)
            .fileImporter(isPresented: $selectingFile,
                          allowedContentTypes: [UTType(filenameExtension: "eml") ?? .data, .data, .text]) { result in
                switch result {
                case .success(let url):
                    message = nil
                    do { message = try LocalMailImport.read(url) }
                    catch { self.error = error.localizedDescription }
                case .failure(let error):
                    if (error as NSError).code != NSUserCancelledError { self.error = LocalMailImport.Failure.unreadable.localizedDescription }
                }
            }
            .confirmationDialog("mail.local.discard".localized, isPresented: $discarding, titleVisibility: .visible) {
                Button("mail.local.discard".localized, role: .destructive) { dismiss() }
                    .accessibilityIdentifier("tracker.mail.local.discard")
                Button("common.cancel".localized, role: .cancel) { }
            }
            .alert("common.error".localized, isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("common.ok".localized) { error = nil }
            } message: { Text(error ?? "") }
        }
    }
}
