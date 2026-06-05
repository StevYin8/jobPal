import SwiftUI

struct PublicTrackArchiveView: View {
    @EnvironmentObject var dataManager: DataManager
    @State private var selectedOpportunity: PublicOpportunity?
    @State private var showingDetail = false

    private var archivedOpportunities: [PublicOpportunity] {
        dataManager.getArchivedPublicOpportunities()
    }

    var body: some View {
        ZStack {
            Color.background
                .ignoresSafeArea(.all, edges: .bottom)

            if archivedOpportunities.isEmpty {
                VStack(spacing: 16) {
                    Image(systemName: "archivebox")
                        .font(.system(size: 48))
                        .foregroundColor(Color(hex: "B42318").opacity(0.8))
                    Text("还没有归档的考公岗位")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(Color.primaryText)
                    Text("归档后会保留在这里，方便你回头查看。")
                        .font(.system(size: 14))
                        .foregroundColor(Color.secondaryText)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, 32)
            } else {
                ScrollView {
                    LazyVStack(spacing: 14) {
                        ForEach(archivedOpportunities) { opportunity in
                            PublicTrackArchiveRow(opportunity: opportunity) {
                                selectedOpportunity = opportunity
                                showingDetail = true
                            } onRestore: {
                                dataManager.unarchivePublicOpportunity(opportunity.id)
                            } onDelete: {
                                dataManager.deletePublicOpportunity(opportunity.id)
                            }
                        }
                    }
                    .padding(16)
                    .padding(.bottom, 32)
                }
            }
        }
        .navigationTitle("考公归档")
        .navigationBarTitleDisplayMode(.inline)
        .background(
            NavigationLink(
                destination: Group {
                    if let selectedOpportunity,
                       let latest = dataManager.getPublicOpportunity(byId: selectedOpportunity.id) {
                        PublicOpportunityDetailView(opportunity: latest)
                            .environmentObject(dataManager)
                    }
                },
                isActive: $showingDetail
            ) {
                EmptyView()
            }
            .hidden()
        )
    }
}

private struct PublicTrackArchiveRow: View {
    let opportunity: PublicOpportunity
    let onOpen: () -> Void
    let onRestore: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text(opportunity.title)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(Color.primaryText)
                Text(opportunity.organizationName)
                    .font(.system(size: 13))
                    .foregroundColor(Color.secondaryText)
                Text(opportunity.category.displayName)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(opportunity.category.tintColor)
            }

            Spacer()

            Button("查看") { onOpen() }
            Button("恢复") { onRestore() }
            Button("删除", role: .destructive) { onDelete() }
        }
        .padding(16)
        .background(Color.secondaryBackground)
        .cornerRadius(14)
    }
}
