import SwiftUI

struct PublicTrackProfileView: View {
    @EnvironmentObject var dataManager: DataManager
    @ObservedObject private var authService = AuthService.shared

    var body: some View {
        ZStack {
            Color.background
                .ignoresSafeArea(.all, edges: .bottom)

            ScrollView {
                VStack(spacing: 16) {
                    headerCard
                    toolSection
                    settingSection
                }
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 120)
            }
        }
        .navigationTitle("我的")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var headerCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                Circle()
                    .fill(Color(hex: "B42318").opacity(0.14))
                    .frame(width: 56, height: 56)
                    .overlay(
                        Image(systemName: "building.columns")
                            .font(.system(size: 22, weight: .semibold))
                            .foregroundColor(Color(hex: "B42318"))
                    )

                VStack(alignment: .leading, spacing: 4) {
                    Text(authService.isLoggedIn ? authService.displayName : "未登录用户")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundColor(Color.primaryText)
                    Text("专注考公岗位、时间节点和偏好管理")
                        .font(.system(size: 14))
                        .foregroundColor(Color.secondaryText)
                }

                Spacer()
            }

            HStack(spacing: 10) {
                statPill(title: "在跟岗位", value: "\(dataManager.activePublicOpportunities.count)")
                statPill(title: "已归档", value: "\(dataManager.getArchivedPublicOpportunities().count)")
                statPill(title: "关注考试", value: "\(dataManager.followedPublicExams.count)")
            }
        }
        .padding(18)
        .background(Color.secondaryBackground)
        .cornerRadius(18)
    }

    private func statPill(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value)
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(Color.primaryText)
            Text(title)
                .font(.system(size: 12))
                .foregroundColor(Color.secondaryText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Color.cardBackground)
        .cornerRadius(14)
    }

    private var toolSection: some View {
        sectionCard(title: "考公工具") {
            NavigationLink(destination: PublicTrackArchiveView().environmentObject(dataManager)) {
                row(icon: "archivebox.fill", title: "考公归档", subtitle: "查看已归档的岗位")
            }
            NavigationLink(destination: PublicPreferenceSettingsView().environmentObject(dataManager)) {
                row(icon: "slider.horizontal.3", title: "考公偏好", subtitle: "地区、学历、专业、应届")
            }
        }
    }

    private var settingSection: some View {
        sectionCard(title: "模式与设置") {
            row(icon: "arrow.left.arrow.right", title: "切换到普通版", subtitle: "回到原来的 JobPal 首页") {
                dataManager.switchMode(to: .standard)
            }
            NavigationLink(destination: DataImportExportView().environmentObject(dataManager)) {
                row(icon: "arrow.up.arrow.down.circle", title: "数据同步", subtitle: "导入、导出与备份")
            }
        }
    }

    private func sectionCard<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title)
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(Color.secondaryText)
            content()
        }
    }

    private func row<Content: View>(icon: String, title: String, subtitle: String, @ViewBuilder trailing: () -> Content) -> some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color(hex: "B42318").opacity(0.12))
                    .frame(width: 40, height: 40)
                Image(systemName: icon)
                    .foregroundColor(Color(hex: "B42318"))
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(Color.primaryText)
                Text(subtitle)
                    .font(.system(size: 13))
                    .foregroundColor(Color.secondaryText)
            }
            Spacer()
            trailing()
        }
        .padding(16)
        .background(Color.secondaryBackground)
        .cornerRadius(16)
    }

    private func row(icon: String, title: String, subtitle: String) -> some View {
        row(icon: icon, title: title, subtitle: subtitle) {
            Image(systemName: "chevron.right")
                .font(.system(size: 12))
                .foregroundColor(Color.tertiaryText)
        }
    }

    private func row(icon: String, title: String, subtitle: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            row(icon: icon, title: title, subtitle: subtitle) {
                Image(systemName: "chevron.right")
                    .font(.system(size: 12))
                    .foregroundColor(Color.tertiaryText)
            }
        }
        .buttonStyle(PlainButtonStyle())
    }
}
