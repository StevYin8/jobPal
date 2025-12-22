//
//  MBTIResultView.swift
//  JobPal
//
//  MBTI 测评结果页面 - 精美 UI 设计
//

import SwiftUI

struct MBTIResultView: View {
    @Environment(\.dismiss) private var dismiss
    let result: MBTIResult
    
    var mbtiType: MBTIType? {
        result.mbtiType
    }
    
    var body: some View {
        NavigationView {
            ZStack {
                // 背景渐变
                backgroundGradient
                
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 20) {
                        // 顶部结果卡片
                        heroCard
                        
                        // 维度分析
                        dimensionAnalysis
                        
                        if let type = mbtiType {
                            // 性格描述
                            personalityCard(type)
                            
                            // 核心优势 & 潜在挑战（并排）
                            strengthsChallengesRow(type)
                            
                            // 职场表现
                            workplaceCard(type)
                            
                            // 人际关系
                            relationshipsCard(type)
                            
                            // 成长建议
                            growthCard(type)
                            
                            // 职业发展建议
                            careerAdviceCard(type)
                            
                            // 适合职业
                            careerCard(type)
                        }
                        
                        // 完成按钮
                        doneButton
                        
                        Spacer(minLength: 30)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                }
            }
            .navigationTitle("mbti.result.title".localized)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: { dismiss() }) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 24))
                            .foregroundStyle(.gray.opacity(0.6))
                    }
                }
            }
        }
    }
    
    // MARK: - Background Gradient
    private var backgroundGradient: some View {
        LinearGradient(
            colors: [
                mbtiType?.color.opacity(0.08) ?? Color.clear,
                Color.background
            ],
            startPoint: .top,
            endPoint: .center
        )
        .ignoresSafeArea()
    }
    
    // MARK: - Hero Card
    private var heroCard: some View {
        VStack(spacing: 0) {
            if let type = mbtiType {
                // 顶部彩色区域
                ZStack {
                    // 背景渐变
                    LinearGradient(
                        colors: [type.color, type.color.opacity(0.7)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    
                    // 装饰圆圈
                    Circle()
                        .fill(Color.white.opacity(0.1))
                        .frame(width: 200, height: 200)
                        .offset(x: -100, y: -80)
                    
                    Circle()
                        .fill(Color.white.opacity(0.1))
                        .frame(width: 150, height: 150)
                        .offset(x: 120, y: 60)
                    
                    VStack(spacing: 12) {
                        // 图标
                        ZStack {
                            Circle()
                                .fill(Color.white.opacity(0.2))
                                .frame(width: 80, height: 80)
                            
                            Image(systemName: type.icon)
                                .font(.system(size: 36))
                                .foregroundColor(.white)
                        }
                        
                        // 类型代码
                        Text(result.type)
                            .font(.system(size: 48, weight: .bold, design: .rounded))
                            .foregroundColor(.white)
                        
                        // 类型名称
                        Text(type.typeName)
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundColor(.white.opacity(0.95))
                        
                        // 分组标签
                        Text(type.group.name)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(type.color)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 6)
                            .background(Color.white)
                            .cornerRadius(20)
                    }
                    .padding(.vertical, 30)
                }
                .frame(height: 260)
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            }
        }
        .shadow(color: mbtiType?.color.opacity(0.3) ?? .clear, radius: 20, x: 0, y: 10)
    }
    
    // MARK: - Dimension Analysis
    private var dimensionAnalysis: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Image(systemName: "chart.bar.fill")
                    .font(.system(size: 18))
                    .foregroundColor(mbtiType?.color ?? .orange)
                Text("mbti.result.dimensions".localized)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(Color.primaryText)
            }
            
            VStack(spacing: 14) {
                ModernDimensionBar(
                    leftLabel: "E",
                    leftName: "mbti.trait.e".localized,
                    rightLabel: "I",
                    rightName: "mbti.trait.i".localized,
                    leftPercentage: result.ePercentage,
                    highlightLeft: result.eScore >= result.iScore,
                    accentColor: mbtiType?.color ?? .orange
                )
                
                ModernDimensionBar(
                    leftLabel: "S",
                    leftName: "mbti.trait.s".localized,
                    rightLabel: "N",
                    rightName: "mbti.trait.n".localized,
                    leftPercentage: result.sPercentage,
                    highlightLeft: result.sScore >= result.nScore,
                    accentColor: mbtiType?.color ?? .orange
                )
                
                ModernDimensionBar(
                    leftLabel: "T",
                    leftName: "mbti.trait.t".localized,
                    rightLabel: "F",
                    rightName: "mbti.trait.f".localized,
                    leftPercentage: result.tPercentage,
                    highlightLeft: result.tScore >= result.fScore,
                    accentColor: mbtiType?.color ?? .orange
                )
                
                ModernDimensionBar(
                    leftLabel: "J",
                    leftName: "mbti.trait.j".localized,
                    rightLabel: "P",
                    rightName: "mbti.trait.p".localized,
                    leftPercentage: result.jPercentage,
                    highlightLeft: result.jScore >= result.pScore,
                    accentColor: mbtiType?.color ?? .orange
                )
            }
        }
        .padding(20)
        .background(Color.white)
        .cornerRadius(20)
        .shadow(color: Color.black.opacity(0.04), radius: 10, x: 0, y: 4)
    }
    
    // MARK: - Personality Card
    private func personalityCard(_ type: MBTIType) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                ZStack {
                    Circle()
                        .fill(type.color.opacity(0.15))
                        .frame(width: 36, height: 36)
                    Image(systemName: "sparkles")
                        .font(.system(size: 16))
                        .foregroundColor(type.color)
                }
                Text("mbti.result.personality".localized)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(Color.primaryText)
            }
            
            Text(type.typeDescription)
                .font(.system(size: 15))
                .foregroundColor(Color.secondaryText)
                .lineSpacing(8)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(
                colors: [type.color.opacity(0.08), type.color.opacity(0.03)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .cornerRadius(20)
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .stroke(type.color.opacity(0.2), lineWidth: 1)
        )
    }
    
    // MARK: - Strengths & Challenges Row
    private func strengthsChallengesRow(_ type: MBTIType) -> some View {
        VStack(spacing: 16) {
            // 核心优势
            ModernListCard(
                icon: "star.fill",
                title: "mbti.result.strengths".localized,
                items: type.strengths,
                iconColor: Color(hex: "10B981"),
                bgGradient: [Color(hex: "10B981").opacity(0.1), Color(hex: "10B981").opacity(0.02)]
            )
            
            // 潜在挑战
            ModernListCard(
                icon: "lightbulb.fill",
                title: "mbti.result.challenges".localized,
                items: type.challenges,
                iconColor: Color(hex: "F59E0B"),
                bgGradient: [Color(hex: "F59E0B").opacity(0.1), Color(hex: "F59E0B").opacity(0.02)],
                bulletStyle: .warning
            )
        }
    }
    
    // MARK: - Workplace Card
    private func workplaceCard(_ type: MBTIType) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                ZStack {
                    Circle()
                        .fill(Color(hex: "3B82F6").opacity(0.15))
                        .frame(width: 36, height: 36)
                    Image(systemName: "building.2.fill")
                        .font(.system(size: 16))
                        .foregroundColor(Color(hex: "3B82F6"))
                }
                Text("mbti.result.workplace".localized)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(Color.primaryText)
            }
            
            Text(type.workplaceStyle)
                .font(.system(size: 15))
                .foregroundColor(Color.secondaryText)
                .lineSpacing(8)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white)
        .cornerRadius(20)
        .shadow(color: Color.black.opacity(0.04), radius: 10, x: 0, y: 4)
    }
    
    // MARK: - Relationships Card
    private func relationshipsCard(_ type: MBTIType) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                ZStack {
                    Circle()
                        .fill(Color(hex: "EC4899").opacity(0.15))
                        .frame(width: 36, height: 36)
                    Image(systemName: "heart.fill")
                        .font(.system(size: 16))
                        .foregroundColor(Color(hex: "EC4899"))
                }
                Text("mbti.result.relationships".localized)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(Color.primaryText)
            }
            
            Text(type.relationships)
                .font(.system(size: 15))
                .foregroundColor(Color.secondaryText)
                .lineSpacing(8)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(
                colors: [Color(hex: "EC4899").opacity(0.08), Color(hex: "EC4899").opacity(0.02)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .cornerRadius(20)
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .stroke(Color(hex: "EC4899").opacity(0.15), lineWidth: 1)
        )
    }
    
    // MARK: - Growth Card
    private func growthCard(_ type: MBTIType) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                ZStack {
                    Circle()
                        .fill(Color(hex: "8B5CF6").opacity(0.15))
                        .frame(width: 36, height: 36)
                    Image(systemName: "arrow.up.forward.circle.fill")
                        .font(.system(size: 18))
                        .foregroundColor(Color(hex: "8B5CF6"))
                }
                Text("mbti.result.growth".localized)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(Color.primaryText)
            }
            
            VStack(spacing: 12) {
                ForEach(Array(type.growthAdvice.enumerated()), id: \.offset) { index, advice in
                    HStack(alignment: .top, spacing: 12) {
                        ZStack {
                            Circle()
                                .fill(
                                    LinearGradient(
                                        colors: [Color(hex: "8B5CF6"), Color(hex: "6366F1")],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .frame(width: 26, height: 26)
                            Text("\(index + 1)")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(.white)
                        }
                        
                        Text(advice)
                            .font(.system(size: 14))
                            .foregroundColor(Color.primaryText)
                            .lineSpacing(5)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(14)
                    .background(Color(hex: "8B5CF6").opacity(0.06))
                    .cornerRadius(14)
                }
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white)
        .cornerRadius(20)
        .shadow(color: Color.black.opacity(0.04), radius: 10, x: 0, y: 4)
    }
    
    // MARK: - Career Advice Card
    private func careerAdviceCard(_ type: MBTIType) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                ZStack {
                    Circle()
                        .fill(Color(hex: "F97316").opacity(0.15))
                        .frame(width: 36, height: 36)
                    Image(systemName: "target")
                        .font(.system(size: 16))
                        .foregroundColor(Color(hex: "F97316"))
                }
                Text("职业发展建议")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(Color.primaryText)
            }
            
            VStack(spacing: 12) {
                careerAdviceItem(title: "求职策略", content: type.jobSearchAdvice, color: Color(hex: "3B82F6"))
                careerAdviceItem(title: "面试技巧", content: type.interviewAdvice, color: Color(hex: "10B981"))
                careerAdviceItem(title: "职业规划", content: type.careerPlanAdvice, color: Color(hex: "8B5CF6"))
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white)
        .cornerRadius(20)
        .shadow(color: Color.black.opacity(0.04), radius: 10, x: 0, y: 4)
    }
    
    private func careerAdviceItem(title: String, content: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(color)
            Text(content)
                .font(.system(size: 14))
                .foregroundColor(Color.primaryText)
                .lineSpacing(5)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(color.opacity(0.06))
        .cornerRadius(14)
    }
    
    // MARK: - Career Card
    private func careerCard(_ type: MBTIType) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                ZStack {
                    Circle()
                        .fill(type.color.opacity(0.15))
                        .frame(width: 36, height: 36)
                    Image(systemName: "briefcase.fill")
                        .font(.system(size: 16))
                        .foregroundColor(type.color)
                }
                Text("mbti.result.careers".localized)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(Color.primaryText)
            }
            
            // 使用 FlexLayout 风格的标签布局
            FlowLayoutView(items: type.suitableCareers, type: type)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(
                colors: [type.color.opacity(0.1), type.color.opacity(0.03)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .cornerRadius(20)
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .stroke(type.color.opacity(0.2), lineWidth: 1)
        )
    }
    
    // MARK: - Done Button
    private var doneButton: some View {
        Button(action: { dismiss() }) {
            HStack(spacing: 8) {
                Text("mbti.result.done".localized)
                    .font(.system(size: 17, weight: .semibold))
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 18))
            }
            .foregroundColor(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 18)
            .background(
                LinearGradient(
                    colors: [
                        mbtiType?.color ?? Color(hex: "FF8C42"),
                        mbtiType?.color.opacity(0.8) ?? Color(hex: "FF6B35")
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
            .cornerRadius(16)
            .shadow(color: mbtiType?.color.opacity(0.4) ?? Color.orange.opacity(0.4), radius: 12, x: 0, y: 6)
        }
        .padding(.top, 10)
    }
}

// MARK: - Modern Dimension Bar
struct ModernDimensionBar: View {
    let leftLabel: String
    let leftName: String
    let rightLabel: String
    let rightName: String
    let leftPercentage: Double
    let highlightLeft: Bool
    let accentColor: Color
    
    var body: some View {
        VStack(spacing: 8) {
            HStack {
                // 左侧标签
                HStack(spacing: 6) {
                    Text(leftLabel)
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .foregroundColor(highlightLeft ? accentColor : Color.gray.opacity(0.4))
                    Text(leftName)
                        .font(.system(size: 12))
                        .foregroundColor(Color.secondaryText)
                }
                
                Spacer()
                
                // 右侧标签
                HStack(spacing: 6) {
                    Text(rightName)
                        .font(.system(size: 12))
                        .foregroundColor(Color.secondaryText)
                    Text(rightLabel)
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .foregroundColor(!highlightLeft ? accentColor : Color.gray.opacity(0.4))
                }
            }
            
            // 进度条
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    // 背景轨道
                    Capsule()
                        .fill(Color.gray.opacity(0.1))
                        .frame(height: 10)
                    
                    // 进度
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [accentColor, accentColor.opacity(0.7)],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: max(geometry.size.width * (leftPercentage / 100), 20), height: 10)
                }
            }
            .frame(height: 10)
            
            // 百分比
            HStack {
                Text(String(format: "%.0f%%", leftPercentage))
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundColor(highlightLeft ? accentColor : Color.gray.opacity(0.5))
                
                Spacer()
                
                Text(String(format: "%.0f%%", 100 - leftPercentage))
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundColor(!highlightLeft ? accentColor : Color.gray.opacity(0.5))
            }
        }
        .padding(14)
        .background(Color.gray.opacity(0.04))
        .cornerRadius(14)
    }
}

// MARK: - Modern List Card
enum BulletStyle {
    case checkmark
    case warning
}

struct ModernListCard: View {
    let icon: String
    let title: String
    let items: [String]
    let iconColor: Color
    let bgGradient: [Color]
    var bulletStyle: BulletStyle = .checkmark
    
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // 标题
            HStack {
                ZStack {
                    Circle()
                        .fill(iconColor.opacity(0.15))
                        .frame(width: 36, height: 36)
                    Image(systemName: icon)
                        .font(.system(size: 16))
                        .foregroundColor(iconColor)
                }
                Text(title)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(Color.primaryText)
            }
            
            // 列表项
            VStack(alignment: .leading, spacing: 10) {
                ForEach(items, id: \.self) { item in
                    HStack(alignment: .top, spacing: 10) {
                        if bulletStyle == .checkmark {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 16))
                                .foregroundColor(iconColor)
                                .padding(.top, 1)
                        } else {
                            Circle()
                                .fill(iconColor)
                                .frame(width: 8, height: 8)
                                .padding(.top, 6)
                        }
                        
                        Text(item)
                            .font(.system(size: 14))
                            .foregroundColor(Color.primaryText)
                            .lineSpacing(5)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(
                colors: bgGradient,
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .cornerRadius(20)
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .stroke(iconColor.opacity(0.15), lineWidth: 1)
        )
    }
}

// MARK: - Flow Layout View for Careers
struct FlowLayoutView: View {
    let items: [String]
    let type: MBTIType
    
    var body: some View {
        LazyVGrid(columns: [
            GridItem(.flexible(), spacing: 10),
            GridItem(.flexible(), spacing: 10)
        ], spacing: 10) {
            ForEach(items, id: \.self) { career in
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 14))
                        .foregroundColor(type.color)
                    Text(career)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(Color.primaryText)
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(Color.white)
                .cornerRadius(12)
                .shadow(color: Color.black.opacity(0.03), radius: 4, x: 0, y: 2)
            }
        }
    }
}

#Preview {
    MBTIResultView(result: MBTIResult(
        type: "INTJ",
        eScore: 2,
        iScore: 5,
        sScore: 3,
        nScore: 4,
        tScore: 5,
        fScore: 2,
        jScore: 4,
        pScore: 3,
        testDate: Date()
    ))
}
