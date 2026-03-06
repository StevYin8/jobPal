import SwiftUI

// FR-11：该文件已从“功能实现”收敛为兼容路由壳，
// Resume 管理的唯一实现以 Views/Profile/ResumeManagementView.swift 为准。
// 说明：当前工程 target 已将本目录下 ResumeManagementView 列为 membership exception，
// 因此此文件仅保留文档化用途，防止后续再次出现双实现漂移。

struct LegacyResumeManagementRouteView: View {
    var body: some View {
        Text("ResumeManagementView 已收敛到 Profile 模块，请使用唯一实现。")
            .font(.system(size: 14))
            .foregroundColor(.secondary)
            .padding()
    }
}
