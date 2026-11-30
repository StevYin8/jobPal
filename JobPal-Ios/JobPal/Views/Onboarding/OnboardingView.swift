//
//  OnboardingView.swift
//  JobPal
//
//  AI引导的新手引导页面
//

import SwiftUI

struct TrackerFirstUseView: View {
    let skip: () -> Void
    let addJob: () -> Void
    var sample: (() -> Void)?

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .largeTitle) private var headlineSize = 42.0

    var body: some View {
        GeometryReader { geometry in
            let inset: CGFloat = geometry.size.width < 390 ? TrackerLayout.inset : 24
            let contentWidth = min(520, geometry.size.width)
            let artworkWidth = max(0, contentWidth - inset * 2)
            let artworkHeight = min(320, geometry.size.height * 0.40, artworkWidth * 0.82)

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    header
                    Spacer(minLength: 20)
                    JoJoWelcomeArtwork()
                        .frame(height: dynamicTypeSize.isAccessibilitySize ? min(artworkHeight, 176) : artworkHeight)
                    introduction
                        .padding(.top, 24)
                    Spacer(minLength: 28)
                    actions
                }
                .padding(.horizontal, inset)
                .padding(.top, 8)
                .padding(.bottom, 12)
                .frame(maxWidth: contentWidth)
                .frame(minHeight: geometry.size.height)
                .frame(maxWidth: .infinity)
            }
        }
        .background(TrackerLayout.canvas.ignoresSafeArea())
    }

    private var header: some View {
        HStack(spacing: 10) {
            TrackerBrandMark(size: 32)
            Text(verbatim: "JobPal")
                .font(.headline.weight(.bold))
                .foregroundStyle(TrackerLayout.ink)
            Spacer(minLength: 12)
            Button(action: skip) {
                Text("jojo.first.use.skip".localized)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(TrackerLayout.label)
                    .multilineTextAlignment(.trailing)
                    .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
                    .contentShape(Rectangle())
            }
            .buttonStyle(TrackerPressStyle())
            .accessibilityIdentifier("onboarding.skip")
        }
    }

    private var introduction: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("jojo.first.use.heading".localized)
                .font(.system(size: headlineSize, weight: .bold))
                .tracking(-0.7)
                .foregroundStyle(TrackerLayout.ink)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("tracker.screen.title")
            Text("jojo.first.use.message".localized)
                .font(.body)
                .foregroundStyle(TrackerLayout.label)
                .lineSpacing(4)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var actions: some View {
        VStack(spacing: 4) {
            Button(action: addJob) {
                HStack(spacing: 12) {
                    Text("jojo.first.use.add".localized)
                        .font(.headline)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Image(systemName: "arrow.forward")
                        .font(.body.weight(.semibold))
                        .accessibilityHidden(true)
                }
                .foregroundStyle(TrackerLayout.color("FFFFFF", dark: "101C33"))
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .frame(minHeight: 56)
                .background(TrackerLayout.blue, in: RoundedRectangle(cornerRadius: 18))
                .contentShape(RoundedRectangle(cornerRadius: 18))
            }
            .buttonStyle(TrackerPressStyle())
            .accessibilityIdentifier("tracker.onboarding.add")

            if let sample {
                Button(action: sample) {
                    Text("tracker.design.onboarding.sample".localized)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(TrackerLayout.blue)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(TrackerPressStyle())
            }
        }
    }
}

private struct JoJoWelcomeArtwork: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hasArrived = false

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let height = geometry.size.height
            let arrived = hasArrived || reduceMotion
            let panel = RoundedRectangle(cornerRadius: 28)
            let routeColor = TrackerLayout.color("78A5D8", dark: "698EBB")

            ZStack {
                panel.fill(
                    LinearGradient(
                        colors: [TrackerLayout.color("EAF5FF", dark: "233F60"), TrackerLayout.color("CFE4FF", dark: "172D4A")],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )

                Circle()
                    .fill(TrackerLayout.color("F3F9FF", dark: "2B4B70"))
                    .frame(width: height * 0.76, height: height * 0.76)
                    .position(x: width * 0.50, y: height * 0.49)

                flightPath(in: geometry.size)
                    .trim(from: 0, to: arrived ? 1 : 0.76)
                    .stroke(routeColor, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [3, 6]))

                Circle()
                    .fill(routeColor)
                    .frame(width: 6, height: 6)
                    .position(x: width * 0.14, y: height * 0.77)

                Circle()
                    .strokeBorder(routeColor, lineWidth: 1.5)
                    .frame(width: 9, height: 9)
                    .opacity(arrived ? 1 : 0)
                    .position(x: width * 0.87, y: height * 0.29)

                JoJoIllustration(pose: .welcome, size: min(width * 0.76, height * 1.11))
                    .rotationEffect(.degrees(arrived ? 0 : -7))
                    .offset(x: arrived ? 0 : -12, y: arrived ? 0 : 16)
                    .position(x: width * 0.51, y: height * 0.50)
            }
            .clipShape(panel)
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
        .animation(reduceMotion ? nil : .timingCurve(0.18, 0.72, 0.28, 1, duration: 0.60), value: hasArrived)
        .onAppear { hasArrived = true }
    }

    private func flightPath(in size: CGSize) -> Path {
        Path { path in
            path.move(to: CGPoint(x: size.width * 0.14, y: size.height * 0.77))
            path.addCurve(
                to: CGPoint(x: size.width * 0.87, y: size.height * 0.29),
                control1: CGPoint(x: size.width * 0.25, y: size.height * 0.48),
                control2: CGPoint(x: size.width * 0.68, y: size.height * 0.85)
            )
        }
    }
}

// MARK: - 新的引导流程视图（用于 App 启动时的强制引导）
struct OnboardingFlowView: View {
    @EnvironmentObject var dataManager: DataManager
    let onComplete: () -> Void
    
    @State private var currentStep = 0
    
    private let steps = [
        OnboardingStep(
            icon: "briefcase.fill",
            title: "onboarding.step1.title",
            description: "onboarding.step1.desc",
            color: Color(hex: "007AFF")
        ),
        OnboardingStep(
            icon: "calendar",
            title: "onboarding.step2.title",
            description: "onboarding.step2.desc",
            color: Color(hex: "34C759")
        ),
        OnboardingStep(
            icon: "chart.bar.fill",
            title: "onboarding.step3.title",
            description: "onboarding.step3.desc",
            color: Color(hex: "FF9500")
        ),
        OnboardingStep(
            icon: "checklist",
            title: "onboarding.step4.title",
            description: "onboarding.step4.desc",
            color: Color(hex: "AF52DE")
        )
    ]
    
    var body: some View {
        ZStack {
            Color.background.ignoresSafeArea()
            
            VStack(spacing: 0) {
                // 顶部进度指示器
                HStack(spacing: 8) {
                    ForEach(0..<steps.count, id: \.self) { index in
                        Capsule()
                            .fill(index <= currentStep ? Color(hex: "007AFF") : Color.gray.opacity(0.3))
                            .frame(height: 4)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, 20)
                
                Spacer()
                
                // 功能介绍步骤
                OnboardingStepView(step: steps[currentStep])
                    .transition(.asymmetric(
                        insertion: .move(edge: .trailing).combined(with: .opacity),
                        removal: .move(edge: .leading).combined(with: .opacity)
                    ))
                    .id(currentStep)
                
                Spacer()
                
                // 底部按钮
                Button(action: {
                    if currentStep < steps.count - 1 {
                        withAnimation(.easeInOut(duration: 0.3)) {
                            currentStep += 1
                        }
                    } else {
                        // 最后一步，完成引导
                        UserDefaults.standard.set(true, forKey: "hasCompletedOnboarding")
                        onComplete()
                    }
                }) {
                    HStack {
                        Text(currentStep == steps.count - 1 ? "onboarding.start.login".localized : "onboarding.next".localized)
                            .font(.system(size: 17, weight: .semibold))
                        
                        Image(systemName: "arrow.right")
                            .font(.system(size: 15, weight: .semibold))
                    }
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 54)
                    .background(Color(hex: "007AFF"))
                    .cornerRadius(14)
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 16)
                
                // 跳过按钮
                Button(action: {
                    UserDefaults.standard.set(true, forKey: "hasCompletedOnboarding")
                    onComplete()
                }) {
                    Text("onboarding.skip".localized)
                        .font(.system(size: 15))
                        .foregroundColor(Color.secondaryText)
                }
                .padding(.bottom, 30)
                .accessibilityIdentifier("onboarding.skip")
            }
        }
    }
}

// MARK: - 原有的 OnboardingView（保留用于其他场景）
struct OnboardingView: View {
    @EnvironmentObject var dataManager: DataManager
    @Binding var isPresented: Bool
    
    @State private var currentStep = 0
    @State private var aiGreeting = ""
    @State private var isLoadingAI = false
    
    private let steps = [
        OnboardingStep(
            icon: "briefcase.fill",
            title: "onboarding.step1.title",
            description: "onboarding.step1.desc",
            color: Color(hex: "007AFF")
        ),
        OnboardingStep(
            icon: "calendar",
            title: "onboarding.step2.title",
            description: "onboarding.step2.desc",
            color: Color(hex: "34C759")
        ),
        OnboardingStep(
            icon: "chart.bar.fill",
            title: "onboarding.step3.title",
            description: "onboarding.step3.desc",
            color: Color(hex: "FF9500")
        ),
        OnboardingStep(
            icon: "checklist",
            title: "onboarding.step4.title",
            description: "onboarding.step4.desc",
            color: Color(hex: "AF52DE")
        )
    ]
    
    var body: some View {
        ZStack {
            Color.background.ignoresSafeArea()
            
            VStack(spacing: 0) {
                // 顶部进度指示器
                HStack(spacing: 8) {
                    ForEach(0..<steps.count, id: \.self) { index in
                        Capsule()
                            .fill(index <= currentStep ? Color(hex: "007AFF") : Color.gray.opacity(0.3))
                            .frame(height: 4)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, 20)
                
                Spacer()
                
                if currentStep < steps.count {
                    // 功能介绍步骤
                    OnboardingStepView(step: steps[currentStep])
                        .transition(.asymmetric(
                            insertion: .move(edge: .trailing).combined(with: .opacity),
                            removal: .move(edge: .leading).combined(with: .opacity)
                        ))
                        .id(currentStep) // 确保视图重建
                } else {
                    // AI欢迎 + 示例数据选择
                    AIWelcomeView(
                        aiGreeting: aiGreeting,
                        isLoading: isLoadingAI,
                        onLoadSampleData: {
                            dataManager.loadSampleData()
                            completeOnboarding()
                        },
                        onStartFresh: {
                            completeOnboarding()
                        }
                    )
                    .transition(.opacity)
                }
                
                Spacer()
                
                // 底部按钮
                if currentStep < steps.count {
                    Button(action: {
                        withAnimation(.easeInOut(duration: 0.3)) {
                            currentStep += 1
                        }
                        if currentStep == steps.count {
                            loadAIGreeting()
                        }
                    }) {
                        HStack {
                            Text(currentStep == steps.count - 1 ? "onboarding.start".localized : "onboarding.next".localized)
                                .font(.system(size: 17, weight: .semibold))
                            
                            Image(systemName: "arrow.right")
                                .font(.system(size: 15, weight: .semibold))
                        }
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 54)
                        .background(Color(hex: "007AFF"))
                        .cornerRadius(14)
                    }
                    .padding(.horizontal, 24)
                    .padding(.bottom, 16)
                    
                    // 跳过按钮
                    Button(action: {
                        withAnimation {
                            currentStep = steps.count
                        }
                        loadAIGreeting()
                    }) {
                        Text("onboarding.skip".localized)
                            .font(.system(size: 15))
                            .foregroundColor(Color.secondaryText)
                    }
                    .padding(.bottom, 30)
                }
            }
        }
    }
    
    // MARK: - AI欢迎语
    
    private func loadAIGreeting() {
        isLoadingAI = true
        
        Task {
            let greeting = await generateAIGreeting()
            await MainActor.run {
                aiGreeting = greeting
                isLoadingAI = false
            }
        }
    }
    
    private func generateAIGreeting() async -> String {
        // 根据语言返回欢迎语
        let isEnglish = LanguageManager.shared.actualLanguage == .english
        
        let greetings: [String]
        if isEnglish {
            greetings = [
                "Hello! I'm your AI Job Assistant 🎯\n\nWhether you're a fresh graduate or an experienced professional, I'll accompany you through every step of your job search. From resume optimization to interview preparation, feel free to ask me anything!",
                "Welcome to JobPal! ✨\n\nAs your AI assistant, I can help analyze job matching, prepare interview questions, and optimize your resume. Let's find your dream job together!",
                "Hi! Ready to start your job hunting journey? 🚀\n\nI'll help you track every application, analyze your data, and provide personalized advice. Remember, every attempt brings you closer to your goal!"
            ]
        } else {
            greetings = [
                "你好！我是你的AI求职助手 🎯\n\n无论你是应届生还是职场老手，我都会陪伴你走过求职的每一步。从简历优化到面试准备，有任何问题随时问我！",
                "欢迎来到JobPal 求职记！✨\n\n作为你的AI助手，我可以帮你分析职位匹配度、准备面试问题、优化简历内容。让我们一起找到理想的工作吧！",
                "Hi！准备好开启求职之旅了吗？🚀\n\n我会帮你追踪每一次投递，分析求职数据，提供个性化建议。记住，每一次尝试都在让你离目标更近！"
            ]
        }
        
        // 模拟网络延迟
        try? await Task.sleep(nanoseconds: 800_000_000)
        
        return greetings.randomElement() ?? greetings[0]
    }
    
    private func completeOnboarding() {
        UserDefaults.standard.set(true, forKey: "hasCompletedOnboarding")
        isPresented = false
    }
}

// MARK: - 引导步骤数据

struct OnboardingStep {
    let icon: String
    let title: String
    let description: String
    let color: Color
}

// MARK: - 引导步骤视图

struct OnboardingStepView: View {
    let step: OnboardingStep
    
    var body: some View {
        VStack(spacing: 24) {
            // 图标
            ZStack {
                Circle()
                    .fill(step.color.opacity(0.15))
                    .frame(width: 120, height: 120)
                
                Image(systemName: step.icon)
                    .font(.system(size: 50))
                    .foregroundColor(step.color)
            }
            
            // 标题
            Text(step.title.localized)
                .font(.system(size: 28, weight: .bold))
                .foregroundColor(Color.primaryText)
                .multilineTextAlignment(.center)
            
            // 描述
            Text(step.description.localized)
                .font(.system(size: 17))
                .foregroundColor(Color.secondaryText)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
        }
    }
}

// MARK: - AI欢迎视图

struct AIWelcomeView: View {
    let aiGreeting: String
    let isLoading: Bool
    let onLoadSampleData: () -> Void
    let onStartFresh: () -> Void
    
    @State private var animatingDots = false
    
    var body: some View {
        VStack(spacing: 24) {
            // AI头像
            ZStack {
                Circle()
                    .fill(LinearGradient(
                        colors: [Color(hex: "007AFF"), Color(hex: "AF52DE")],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ))
                    .frame(width: 100, height: 100)
                
                Image(systemName: "sparkles")
                    .font(.system(size: 40))
                    .foregroundColor(.white)
            }
            
            // AI消息气泡
            if isLoading {
                HStack(spacing: 8) {
                    ForEach(0..<3, id: \.self) { i in
                        Circle()
                            .fill(Color(hex: "007AFF"))
                            .frame(width: 10, height: 10)
                            .scaleEffect(animatingDots ? 1.0 : 0.5)
                            .animation(
                                Animation.easeInOut(duration: 0.6)
                                    .repeatForever()
                                    .delay(Double(i) * 0.2),
                                value: animatingDots
                            )
                    }
                }
                .padding(.vertical, 20)
                .onAppear {
                    animatingDots = true
                }
            } else {
                Text(aiGreeting)
                    .font(.system(size: 16))
                    .foregroundColor(Color.primaryText)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
                    .padding(.vertical, 20)
                    .background(Color.secondaryBackground)
                    .cornerRadius(16)
                    .padding(.horizontal, 24)
            }
            
            // 选项按钮
            if !isLoading {
                VStack(spacing: 12) {
                    // 加载示例数据
                    Button(action: onLoadSampleData) {
                        HStack {
                            Image(systemName: "doc.on.doc.fill")
                                .font(.system(size: 18))
                            
                            VStack(alignment: .leading, spacing: 2) {
                                Text("onboarding.load.sample".localized)
                                    .font(.system(size: 16, weight: .semibold))
                                Text("onboarding.load.sample.hint".localized)
                                    .font(.system(size: 12))
                                    .opacity(0.8)
                            }
                            
                            Spacer()
                            
                            Image(systemName: "chevron.right")
                        }
                        .foregroundColor(.white)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 14)
                        .background(Color(hex: "007AFF"))
                        .cornerRadius(12)
                    }
                    
                    // 直接开始
                    Button(action: onStartFresh) {
                        HStack {
                            Image(systemName: "plus.circle.fill")
                                .font(.system(size: 18))
                            
                            Text("onboarding.start.fresh".localized)
                                .font(.system(size: 16, weight: .medium))
                            
                            Spacer()
                            
                            Image(systemName: "chevron.right")
                        }
                        .foregroundColor(Color.primaryText)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 14)
                        .background(Color.secondaryBackground)
                        .cornerRadius(12)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, 16)
            }
        }
    }
}

#Preview {
    OnboardingView(isPresented: .constant(true))
        .environmentObject(DataManager())
}
