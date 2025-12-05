//
//  MBTITestEntryView.swift
//  JobPal
//
//  MBTI 测评入口页面
//

import SwiftUI

struct MBTITestEntryView: View {
    @StateObject private var testManager = MBTITestManager.shared
    @State private var showingTest = false
    @State private var selectedResult: MBTIResult?
    
    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                // 顶部横幅
                headerBanner
                
                // 核心权益
                benefitsSection
                
                // 开始测评按钮
                startButton
                
                // 历史记录
                if !testManager.testResults.isEmpty {
                    historySection
                }
                
                Spacer(minLength: 100)
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
        }
        .background(Color.background)
        .navigationTitle("mbti.title".localized)
        .navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(isPresented: $showingTest) {
            MBTITestView(showingTest: $showingTest, onComplete: { result in
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    selectedResult = result
                }
            })
        }
        .sheet(item: $selectedResult) { result in
            MBTIResultView(result: result)
        }
    }
    
    // MARK: - Header Banner
    private var headerBanner: some View {
        VStack(spacing: 12) {
            // 拼图图标
            HStack(spacing: -8) {
                ForEach(["ENTJ", "ESTP", "INTP", "ISFP"], id: \.self) { type in
                    Text(type)
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(
                            RoundedRectangle(cornerRadius: 6)
                                .fill(colorForType(type))
                        )
                }
            }
            
            Text("mbti.banner.title".localized)
                .font(.system(size: 26, weight: .bold))
                .foregroundColor(Color.primaryText)
            
            Text("mbti.banner.subtitle".localized)
                .font(.system(size: 15))
                .foregroundColor(Color.secondaryText)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 30)
        .background(
            LinearGradient(
                colors: [Color(hex: "FFF5E6"), Color(hex: "FFE4CC")],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .cornerRadius(16)
    }
    
    // MARK: - Benefits Section
    private var benefitsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("mbti.benefits.title".localized)
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(Color.primaryText)
            
            HStack(spacing: 16) {
                BenefitItem(icon: "doc.text.magnifyingglass", title: "mbti.benefit.report".localized)
                BenefitItem(icon: "target", title: "mbti.benefit.career".localized)
                BenefitItem(icon: "chart.bar.xaxis", title: "mbti.benefit.analysis".localized)
            }
        }
        .padding(16)
        .background(Color.secondaryBackground)
        .cornerRadius(12)
    }
    
    // MARK: - Start Button
    private var startButton: some View {
        VStack(spacing: 12) {
            Button(action: {
                testManager.startNewTest()
                showingTest = true
            }) {
                HStack {
                    Image(systemName: "play.fill")
                        .font(.system(size: 16))
                    Text("mbti.start.test".localized)
                        .font(.system(size: 17, weight: .semibold))
                }
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .background(
                    LinearGradient(
                        colors: [Color(hex: "FF8C42"), Color(hex: "FF6B35")],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .cornerRadius(12)
            }
            
            HStack(spacing: 16) {
                Label("mbti.info.time".localized, systemImage: "clock")
                Label("mbti.info.questions".localized, systemImage: "list.bullet")
            }
            .font(.system(size: 13))
            .foregroundColor(Color.secondaryText)
        }
    }
    
    // MARK: - History Section
    private var historySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("mbti.history.title".localized)
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(Color.primaryText)
            
            ForEach(testManager.testResults.prefix(5)) { result in
                Button(action: {
                    selectedResult = result
                }) {
                    HistoryResultRow(result: result)
                }
                .buttonStyle(PlainButtonStyle())
            }
        }
        .padding(16)
        .background(Color.secondaryBackground)
        .cornerRadius(12)
    }
    
    // MARK: - Helper
    private func colorForType(_ type: String) -> Color {
        if let mbtiType = MBTIType(rawValue: type) {
            return mbtiType.color
        }
        return Color.gray
    }
}

// MARK: - Benefit Item
struct BenefitItem: View {
    let icon: String
    let title: String
    
    var body: some View {
        VStack(spacing: 8) {
            ZStack {
                Circle()
                    .fill(Color(hex: "FFF5E6"))
                    .frame(width: 50, height: 50)
                
                Image(systemName: icon)
                    .font(.system(size: 20))
                    .foregroundColor(Color(hex: "FF8C42"))
            }
            
            Text(title)
                .font(.system(size: 12))
                .foregroundColor(Color.primaryText)
                .multilineTextAlignment(.center)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - History Result Row
struct HistoryResultRow: View {
    let result: MBTIResult
    
    var body: some View {
        HStack(spacing: 12) {
            // 类型标签
            if let mbtiType = result.mbtiType {
                ZStack {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(mbtiType.color.opacity(0.15))
                        .frame(width: 60, height: 40)
                    
                    Text(result.type)
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(mbtiType.color)
                }
                
                VStack(alignment: .leading, spacing: 4) {
                    Text(mbtiType.typeName)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(Color.primaryText)
                    
                    Text(formatDate(result.testDate))
                        .font(.system(size: 12))
                        .foregroundColor(Color.secondaryText)
                }
            }
            
            Spacer()
            
            Image(systemName: "chevron.right")
                .font(.system(size: 14))
                .foregroundColor(Color.tertiaryText)
        }
        .padding(12)
        .background(Color.tertiaryBackground)
        .cornerRadius(10)
    }
    
    private func formatDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }
}

#Preview {
    NavigationView {
        MBTITestEntryView()
    }
}
