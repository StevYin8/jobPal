import SwiftUI

struct MailStorageRecoverySection: View {
    @ObservedObject private var manager = MailTrackingManager.shared

    var body: some View {
        if manager.hasStorageReadFailure {
            Section {
                Text("mail.storage.read.failed".localized).foregroundStyle(Color.secondaryText)
                Button("mail.storage.retry".localized) { manager.reloadFromStorage() }
                    .accessibilityIdentifier("tracker.mail.storage.retry")
            }
        }
    }
}
