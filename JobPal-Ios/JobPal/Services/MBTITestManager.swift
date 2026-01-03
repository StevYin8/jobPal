//
//  MBTITestManager.swift
//  JobPal
//
//  MBTI 测评管理器 - 处理测评流程和结果计算
//

import Foundation

class MBTITestManager: ObservableObject {
    static let shared = MBTITestManager()
    
    // MARK: - Storage Keys
    private let resultsKey = "mbti_test_results"
    
    // MARK: - Published Properties
    @Published var answers: [Int: String] = [:]  // questionId -> "A" or "B"
    @Published var currentQuestionIndex: Int = 0
    @Published var isTestInProgress: Bool = false
    @Published var testResults: [MBTIResult] = []
    @Published var questions: [MBTIQuestion] = []  // 打乱后的题目
    
    var progress: Double {
        guard !questions.isEmpty else { return 0 }
        return Double(answers.count) / Double(questions.count)
    }
    
    var isTestComplete: Bool {
        answers.count == questions.count
    }
    
    var latestResult: MBTIResult? {
        testResults.first
    }
    
    // MARK: - Initialization
    private init() {
        loadResults()
    }
    
    // MARK: - Test Flow
    
    func startNewTest() {
        answers = [:]
        currentQuestionIndex = 0
        questions = MBTIQuestionBank.getShuffledQuestions()  // 打乱题目顺序
        isTestInProgress = true
    }
    
    func answerQuestion(questionId: Int, answer: String) {
        answers[questionId] = answer
        
        // 自动前进到下一题
        if currentQuestionIndex < questions.count - 1 {
            currentQuestionIndex += 1
        }
    }
    
    func goToPreviousQuestion() {
        if currentQuestionIndex > 0 {
            currentQuestionIndex -= 1
        }
    }
    
    func goToNextQuestion() {
        if currentQuestionIndex < questions.count - 1 {
            currentQuestionIndex += 1
        }
    }
    
    func cancelTest() {
        answers = [:]
        currentQuestionIndex = 0
        isTestInProgress = false
    }
    
    // MARK: - Calculate Result
    
    func calculateResult() -> MBTIResult? {
        guard isTestComplete else { return nil }
        
        var eScore = 0, iScore = 0
        var sScore = 0, nScore = 0
        var tScore = 0, fScore = 0
        var jScore = 0, pScore = 0
        
        for question in questions {
            guard let answer = answers[question.id] else { continue }
            
            switch question.dimension {
            case .EI:
                if answer == "A" { eScore += 1 } else { iScore += 1 }
            case .SN:
                if answer == "A" { sScore += 1 } else { nScore += 1 }
            case .TF:
                if answer == "A" { tScore += 1 } else { fScore += 1 }
            case .JP:
                if answer == "A" { jScore += 1 } else { pScore += 1 }
            }
        }
        
        // 确定类型
        let e = eScore >= iScore ? "E" : "I"
        let s = sScore >= nScore ? "S" : "N"
        let t = tScore >= fScore ? "T" : "F"
        let j = jScore >= pScore ? "J" : "P"
        
        let typeString = "\(e)\(s)\(t)\(j)"
        
        let result = MBTIResult(
            type: typeString,
            eScore: eScore,
            iScore: iScore,
            sScore: sScore,
            nScore: nScore,
            tScore: tScore,
            fScore: fScore,
            jScore: jScore,
            pScore: pScore,
            testDate: Date()
        )
        
        // 保存结果
        testResults.insert(result, at: 0)
        saveResults()
        
        isTestInProgress = false
        
        return result
    }
    
    // MARK: - Persistence
    
    private func saveResults() {
        if let data = try? JSONEncoder().encode(testResults) {
            UserDefaults.standard.set(data, forKey: resultsKey)
        }
    }
    
    private func loadResults() {
        guard let data = UserDefaults.standard.data(forKey: resultsKey),
              let results = try? JSONDecoder().decode([MBTIResult].self, from: data) else {
            return
        }
        testResults = results
    }
    
    func deleteResult(_ result: MBTIResult) {
        testResults.removeAll { $0.id == result.id }
        saveResults()
    }
    
    func clearAllResults() {
        testResults = []
        saveResults()
    }
}
