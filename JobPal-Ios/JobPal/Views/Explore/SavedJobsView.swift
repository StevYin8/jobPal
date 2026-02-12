//
//  SavedJobsView.swift
//  JobPal
//
//  我的收藏页面 - 展示用户收藏的职位列表
//

import SwiftUI

struct SavedJobsView: View {
    @StateObject private var savedJobsService = SavedJobsService.shared
    @State private var selectedJobId: Int?
    @State private var showingJobDetail = false
    
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        ZStack {
            Color.background
                .ignoresSafeArea()
            
            if savedJobsService.isLoading && savedJobsService.savedJobs.isEmpty {
                loadingView
            } else if savedJobsService.savedJobs.isEmpty {
                emptyView
            } else {
                savedJobsList
            }
        }
        .navigationTitle("explore.saved.title".localized)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Text("\(savedJobsService.savedCount)")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(Color.primaryAccent)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Color.primaryAccent.opacity(0.1))
                    .cornerRadius(12)
            }
        }
        .background(
            NavigationLink(
                destination: Group {
                    if let jobId = selectedJobId {
                        JobListingDetailView(jobId: jobId)
                    }
                },
                isActive: $showingJobDetail
            ) {
                EmptyView()
            }
            .hidden()
        )
        .task {
            await savedJobsService.fetchSavedJobs()
        }
    }
    
    // MARK: - Loading View
    private var loadingView: some View {
        VStack(spacing: 16) {
            ProgressView()
                .scaleEffect(1.2)
            Text("explore.loading".localized)
                .font(.system(size: 14))
                .foregroundColor(Color.secondaryText)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    
    // MARK: - Empty View
    private var emptyView: some View {
        VStack(spacing: 20) {
            Image(systemName: "heart.slash")
                .font(.system(size: 56))
                .foregroundColor(Color.tertiaryText)
            
            Text("explore.saved.empty.title".localized)
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(Color.primaryText)
            
            Text("explore.saved.empty.subtitle".localized)
                .font(.system(size: 14))
                .foregroundColor(Color.secondaryText)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
            
            Button(action: {
                dismiss()
            }) {
                Text("explore.saved.go.explore".localized)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(.white)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 12)
                    .background(Color.primaryAccent)
                    .cornerRadius(20)
            }
            .padding(.top, 8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    
    // MARK: - Saved Jobs List
    private var savedJobsList: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                ForEach(savedJobsService.savedJobs) { job in
                    SavedJobCard(job: job) {
                        selectedJobId = job.jobId
                        showingJobDetail = true
                    } onUnsave: {
                        Task {
                            await savedJobsService.unsaveJob(jobId: job.jobId)
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .padding(.bottom, 80)
        }
        .refreshable {
            await savedJobsService.fetchSavedJobs()
        }
    }
}

// MARK: - Saved Job Card
struct SavedJobCard: View {
    let job: SavedJobItem
    let onTap: () -> Void
    let onUnsave: () -> Void
    
    @State private var showingUnsaveAlert = false
    
    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 12) {
                // 顶部：职位名称和薪资
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(job.title)
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundColor(Color.primaryText)
                            .lineLimit(1)
                        
                        Text(job.company)
                            .font(.system(size: 14))
                            .foregroundColor(Color.secondaryText)
                            .lineLimit(1)
                    }
                    
                    Spacer()
                    
                    // 薪资
                    Text(job.formattedSalary)
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(Color.primaryAccent)
                }
                
                // 中间：标签区域
                HStack(spacing: 6) {
                    // 城市（精致标签样式）
                    if let cityText = job.formattedCity {
                        HStack(spacing: 3) {
                            Image(systemName: "mappin.circle.fill")
                                .font(.system(size: 10))
                            Text(cityText)
                                .font(.system(size: 11, weight: .medium))
                        }
                        .foregroundColor(Color(hex: "5B7FA3"))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color(hex: "5B7FA3").opacity(0.1))
                        .cornerRadius(10)
                    }
                    
                    if job.isRemote {
                        TagView(text: "远程", style: .highlight)
                    }
                    
                    Spacer()
                    
                    // 取消收藏按钮
                    Button(action: {
                        showingUnsaveAlert = true
                    }) {
                        Image(systemName: "heart.fill")
                            .font(.system(size: 18))
                            .foregroundColor(Color.error)
                    }
                }
                
                // 底部：收藏时间和来源
                HStack {
                    HStack(spacing: 4) {
                        Image(systemName: "clock")
                            .font(.system(size: 11))
                        Text(formatSavedDate(job.savedAt))
                            .font(.system(size: 12))
                    }
                    .foregroundColor(Color.tertiaryText)
                    
                    Spacer()
                    
                    SourceTag(
                        source: job.source,
                        displayName: job.sourceDisplayName,
                        color: sourceColor(job.source)
                    )
                }
            }
            .padding(16)
            .background(Color.secondaryBackground)
            .cornerRadius(12)
            .shadow(color: Color.black.opacity(0.04), radius: 8, x: 0, y: 2)
        }
        .buttonStyle(PlainButtonStyle())
        .alert("explore.saved.unsave.title".localized, isPresented: $showingUnsaveAlert) {
            Button("common.cancel".localized, role: .cancel) {}
            Button("explore.saved.unsave.confirm".localized, role: .destructive) {
                onUnsave()
            }
        } message: {
            Text("explore.saved.unsave.message".localized)
        }
    }
    
    private func formatSavedDate(_ date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .short
        formatter.locale = Locale.current
        return formatter.localizedString(for: date, relativeTo: Date())
    }
    
    private func sourceColor(_ source: String) -> String {
        switch source.lowercased() {
        case "v2ex": return "778087"
        case "eleduck": return "E8B730"
        case "guopin": return "CC3333"
        case "boss": return "00BFA5"
        case "lagou": return "19BD6C"
        case "zhipin": return "2D8CF0"
        case "liepin": return "F26522"
        default: return "6B7F8E"
        }
    }
}

// MARK: - Preview
struct SavedJobsView_Previews: PreviewProvider {
    static var previews: some View {
        NavigationView {
            SavedJobsView()
        }
    }
}
