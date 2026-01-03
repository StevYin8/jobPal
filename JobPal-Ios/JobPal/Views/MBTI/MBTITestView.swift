//
//  MBTITestView.swift
//  JobPal
//
//  MBTI 测评答题页面
//

import SwiftUI

struct MBTITestView: View {
    @StateObject private var testManager = MBTITestManager.shared
    @Binding var showingTest: Bool
    var onComplete: (MBTIResult) -> Void
    
    @State private var showingExitAlert = false
    
    var currentQuestion: MBTIQuestion? {
        guard testManager.currentQuestionIndex < testManager.questions.count else { return nil }
        return testManager.questions[testManager.currentQuestionIndex]
    }
    
    var body: some View {
        ZStack {
            Color.background.ignoresSafeArea()
            
            VStack(spacing: 0) {
                // 顶部导航栏
                topBar
                
                // 进度条
                progressBar
                
                // 题目内容
                if let question = currentQuestion {
                    questionContent(question)
                }
                
                Spacer()
                
                // 底部按钮
                bottomButtons
            }
        }
        .alert("mbti.exit.title".localized, isPresented: $showingExitAlert) {
            Button("mbti.exit.cancel".localized, role: .cancel) { }
            Button("mbti.exit.confirm".localized, role: .destructive) {
                testManager.cancelTest()
                showingTest = false
            }
        } message: {
            Text("mbti.exit.message".localized)
        }
    }
    
    // MARK: - Top Bar
    private var topBar: some View {
        HStack {
            Button(action: {
                showingExitAlert = true
            }) {
                Image(systemName: "xmark")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundColor(Color.primaryText)
                    .frame(width: 44, height: 44)
            }
            
            Spacer()
            
            Text("\(testManager.currentQuestionIndex + 1) / \(testManager.questions.count)")
                .font(.system(size: 16, weight: .medium))
                .foregroundColor(Color.secondaryText)
            
            Spacer()
            
            // 占位
            Color.clear.frame(width: 44, height: 44)
        }
        .padding(.horizontal, 8)
    }
    
    // MARK: - Progress Bar
    private var progressBar: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color.tertiaryBackground)
                    .frame(height: 8)
                
                RoundedRectangle(cornerRadius: 4)
                    .fill(
                        LinearGradient(
                            colors: [Color(hex: "FF8C42"), Color(hex: "FF6B35")],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: geometry.size.width * testManager.progress, height: 8)
                    .animation(.easeInOut(duration: 0.3), value: testManager.progress)
            }
        }
        .frame(height: 8)
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
    }
    
    // MARK: - Question Content
    private func questionContent(_ question: MBTIQuestion) -> some View {
        VStack(spacing: 24) {
            // 维度标签
            Text(question.dimension.description)
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(Color(hex: "FF8C42"))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Color(hex: "FFF5E6"))
                .cornerRadius(16)
            
            // 问题
            Text(question.question)
                .font(.system(size: 20, weight: .semibold))
                .foregroundColor(Color.primaryText)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 20)
                .fixedSize(horizontal: false, vertical: true)
            
            Spacer().frame(height: 20)
            
            // 选项
            VStack(spacing: 16) {
                OptionButton(
                    text: question.optionA,
                    isSelected: testManager.answers[question.id] == "A",
                    action: {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            testManager.answerQuestion(questionId: question.id, answer: "A")
                        }
                    }
                )
                
                OptionButton(
                    text: question.optionB,
                    isSelected: testManager.answers[question.id] == "B",
                    action: {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            testManager.answerQuestion(questionId: question.id, answer: "B")
                        }
                    }
                )
            }
            .padding(.horizontal, 20)
        }
        .padding(.top, 20)
    }
    
    // MARK: - Bottom Buttons
    private var bottomButtons: some View {
        HStack(spacing: 16) {
            // 上一题
            Button(action: {
                withAnimation {
                    testManager.goToPreviousQuestion()
                }
            }) {
                HStack {
                    Image(systemName: "chevron.left")
                    Text("mbti.previous".localized)
                }
                .font(.system(size: 16, weight: .medium))
                .foregroundColor(testManager.currentQuestionIndex > 0 ? Color.primaryText : Color.tertiaryText)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .background(Color.secondaryBackground)
                .cornerRadius(12)
            }
            .disabled(testManager.currentQuestionIndex == 0)
            
            // 下一题 / 完成
            if testManager.currentQuestionIndex == testManager.questions.count - 1 {
                Button(action: {
                    if let result = testManager.calculateResult() {
                        showingTest = false
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                            onComplete(result)
                        }
                    }
                }) {
                    HStack {
                        Text("mbti.complete".localized)
                        Image(systemName: "checkmark")
                    }
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background(
                        testManager.isTestComplete ?
                        LinearGradient(
                            colors: [Color(hex: "FF8C42"), Color(hex: "FF6B35")],
                            startPoint: .leading,
                            endPoint: .trailing
                        ) :
                        LinearGradient(
                            colors: [Color.gray.opacity(0.5), Color.gray.opacity(0.5)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .cornerRadius(12)
                }
                .disabled(!testManager.isTestComplete)
            } else {
                Button(action: {
                    withAnimation {
                        testManager.goToNextQuestion()
                    }
                }) {
                    HStack {
                        Text("mbti.next".localized)
                        Image(systemName: "chevron.right")
                    }
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(Color.primaryText)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background(Color.secondaryBackground)
                    .cornerRadius(12)
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 34)
    }
}

// MARK: - Option Button
struct OptionButton: View {
    let text: String
    let isSelected: Bool
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            HStack {
                Text(text)
                    .font(.system(size: 16))
                    .foregroundColor(isSelected ? .white : Color.primaryText)
                    .multilineTextAlignment(.leading)
                
                Spacer()
                
                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 22))
                        .foregroundColor(.white)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(isSelected ? Color(hex: "FF8C42") : Color.secondaryBackground)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(isSelected ? Color.clear : Color.divider, lineWidth: 1)
            )
        }
        .buttonStyle(PlainButtonStyle())
    }
}

#Preview {
    MBTITestView(showingTest: .constant(true), onComplete: { _ in })
}
