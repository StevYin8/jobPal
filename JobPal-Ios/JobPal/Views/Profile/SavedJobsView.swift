import SwiftUI

struct SavedJobsView: View {
    @EnvironmentObject var dataManager: DataManager
    @State private var savedJobs: [Job] = []
    @State private var isLoading = true
    
    // 模拟数据，实际应用中应从dataManager获取
    // 注意：wishlist 状态的职位不应有 applicationDate
    let demoJobs = [
        Job(id: UUID(), companyName: "腾讯", position: "iOS开发工程师", status: .wishlist, interviews: [], applicationDate: nil, salary: "25K-35K", logo: nil, location: "深圳", description: "负责腾讯iOS应用开发"),
        Job(id: UUID(), companyName: "阿里巴巴", position: "前端开发工程师", status: .wishlist, interviews: [], applicationDate: nil, salary: "30K-40K", logo: nil, location: "杭州", description: "负责阿里电商平台前端开发"),
        Job(id: UUID(), companyName: "字节跳动", position: "移动开发工程师", status: .wishlist, interviews: [], applicationDate: nil, salary: "35K-45K", logo: nil, location: "北京", description: "负责抖音App功能开发")
    ]
    
    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                if isLoading {
                    // 加载状态
                    ProgressView()
                        .frame(maxWidth: .infinity, minHeight: 200)
                } else if savedJobs.isEmpty {
                    // 空状态
                    VStack(spacing: 16) {
                        Image(systemName: "star.slash")
                            .font(.system(size: 48))
                            .foregroundColor(Color(hex: "CCCCCC"))
                            .padding(.bottom, 8)
                        
                        Text("savedjobs.empty.title".localized)
                            .font(.system(size: 18, weight: .medium))
                        
                        Text("savedjobs.empty.subtitle".localized)
                            .font(.system(size: 14))
                            .foregroundColor(.gray)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 32)
                    }
                    .frame(maxWidth: .infinity, minHeight: 300)
                    .padding(.top, 40)
                } else {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("savedjobs.saved.count".localized(with: savedJobs.count))
                            .font(.system(size: 16))
                            .foregroundColor(.gray)
                            .padding(.horizontal, 16)
                    
                        ForEach(savedJobs) { job in
                            SavedJobCard(job: job)
                        }
                    }
                    .padding(.top, 8)
                }
            }
            .padding(.horizontal, 16)
        }
        .background(Color(hex: "F7F7F7").edgesIgnoringSafeArea(.all))
        .navigationBarTitle("savedjobs.title".localized, displayMode: .inline)
        .onAppear {
            // 模拟加载数据
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                // 从dataManager获取数据，并确保每个Job的面试记录是最新的
                var updatedJobs = self.demoJobs
                
                // 对于实际应用，应该从dataManager获取收藏的职位
                // 这里我们仍然使用demoJobs，但更新其中的面试记录
                for i in 0..<updatedJobs.count {
                    // 为每个Job获取最新的面试记录
                    let jobId = updatedJobs[i].id
                    let interviews = self.dataManager.getInterviews(forJobId: jobId)
                    updatedJobs[i].interviews = interviews
                }
                
                self.savedJobs = updatedJobs
                self.isLoading = false
            }
        }
    }
}

struct SavedJobCard: View {
    var job: Job
    @State private var showingActionSheet = false
    @State private var showingJobDetail = false
    @EnvironmentObject var dataManager: DataManager
    
    var body: some View {
        NavigationLink(destination: JobDetailView(job: job).environmentObject(dataManager)) {
            VStack(alignment: .leading, spacing: 16) {
                // 公司和职位信息
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(job.companyName)
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundColor(.black)
                        
                        Text(job.position)
                            .font(.system(size: 16))
                            .foregroundColor(.gray)
                    }
                    
                    Spacer()
                    
                    Button(action: {
                        showingActionSheet = true
                    }) {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 20))
                            .foregroundColor(.gray)
                    }
                    .buttonStyle(PlainButtonStyle())
                }
                
                // 进度条
                UnifiedProgressTrackView(status: job.status, job: job)
                    .environmentObject(dataManager)
                
                // 最近面试
                if !job.interviews.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("savedjobs.recent.interview".localized)
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(.black)
                        ForEach(job.interviews.prefix(2)) { interview in
                            InterviewItemView(interview: interview)
                        }
                    }
                }
            }
            .padding(16)
            .background(Color.white)
            .cornerRadius(12)
            .shadow(color: Color.black.opacity(0.05), radius: 5, x: 0, y: 2)
        }
        .buttonStyle(PlainButtonStyle())
        .sheet(isPresented: $showingJobDetail) {
            NavigationView {
                JobDetailView(job: job)
                    .environmentObject(dataManager)
            }
        }
        .actionSheet(isPresented: $showingActionSheet) {
            ActionSheet(
                title: Text(job.position),
                message: Text(job.companyName),
                buttons: [
                    .default(Text("savedjobs.add.to.applied".localized)) {
                        // 处理添加到已申请操作
                    },
                    .destructive(Text("savedjobs.unsave".localized)) {
                        // 处理取消收藏操作
                    },
                    .cancel()
                ]
            )
        }
    }
}

struct JobTagView: View {
    var text: String
    var icon: String
    
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 12))
                .foregroundColor(Color(hex: "666666"))
            
            Text(text)
                .font(.system(size: 13))
                .foregroundColor(Color(hex: "666666"))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Color(hex: "F5F5F5"))
        .cornerRadius(4)
    }
}

struct SavedJobsView_Previews: PreviewProvider {
    static var previews: some View {
        SavedJobsView()
    }
} 
