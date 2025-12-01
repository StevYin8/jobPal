//
//  UpdateApplicationResultView.swift
//  JobPal
//
//  更新申请结果区域 - 添加面试 / 反馈拒绝
//

import SwiftUI

struct UpdateApplicationResultView: View {
    let job: Job
    var onAddInterview: () -> Void
    var onMarkRejected: () -> Void
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // 标题
            Text("jobdetail.update.result.title".localized)
                .font(.system(size: 13))
                .foregroundColor(Color(hex: "999999"))
            
            // 按钮组
            HStack(spacing: 12) {
                // 添加面试按钮
                Button(action: onAddInterview) {
                    HStack(spacing: 6) {
                        Image(systemName: "calendar.badge.plus")
                            .font(.system(size: 14))
                        
                        Text("jobdetail.add.interview.button".localized)
                            .font(.system(size: 14, weight: .medium))
                    }
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(Color(hex: "34C759"))
                    .cornerRadius(10)
                }
                
                // 反馈拒绝按钮
                Button(action: onMarkRejected) {
                    HStack(spacing: 6) {
                        Image(systemName: "xmark.circle")
                            .font(.system(size: 14))
                        
                        Text("jobdetail.mark.rejected.button".localized)
                            .font(.system(size: 14, weight: .medium))
                    }
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(Color(hex: "FF3B30"))
                    .cornerRadius(10)
                }
            }
        }
        .padding(16)
        .background(Color.secondaryBackground)
        .cornerRadius(12)
    }
}
