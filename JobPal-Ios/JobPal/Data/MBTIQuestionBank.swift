//
//  MBTIQuestionBank.swift
//  JobPal
//
//  MBTI 测评题库 - 48题专业版（每维度12题）
//

import Foundation

struct MBTIQuestionBank {
    
    /// 获取打乱顺序的题目
    static func getShuffledQuestions() -> [MBTIQuestion] {
        allQuestions.shuffled()
    }
    
    /// 所有题目（原始顺序）
    static var allQuestions: [MBTIQuestion] {
        [
            // ============ E/I 维度题目 (12题) ============
            MBTIQuestion(id: 1, question: "mbti.q1".localized, optionA: "mbti.q1.a".localized, optionB: "mbti.q1.b".localized, dimension: .EI),
            MBTIQuestion(id: 2, question: "mbti.q2".localized, optionA: "mbti.q2.a".localized, optionB: "mbti.q2.b".localized, dimension: .EI),
            MBTIQuestion(id: 3, question: "mbti.q3".localized, optionA: "mbti.q3.a".localized, optionB: "mbti.q3.b".localized, dimension: .EI),
            MBTIQuestion(id: 4, question: "mbti.q4".localized, optionA: "mbti.q4.a".localized, optionB: "mbti.q4.b".localized, dimension: .EI),
            MBTIQuestion(id: 5, question: "mbti.q5".localized, optionA: "mbti.q5.a".localized, optionB: "mbti.q5.b".localized, dimension: .EI),
            MBTIQuestion(id: 6, question: "mbti.q6".localized, optionA: "mbti.q6.a".localized, optionB: "mbti.q6.b".localized, dimension: .EI),
            MBTIQuestion(id: 7, question: "mbti.q7".localized, optionA: "mbti.q7.a".localized, optionB: "mbti.q7.b".localized, dimension: .EI),
            MBTIQuestion(id: 8, question: "mbti.q8".localized, optionA: "mbti.q8.a".localized, optionB: "mbti.q8.b".localized, dimension: .EI),
            MBTIQuestion(id: 9, question: "mbti.q9".localized, optionA: "mbti.q9.a".localized, optionB: "mbti.q9.b".localized, dimension: .EI),
            MBTIQuestion(id: 10, question: "mbti.q10".localized, optionA: "mbti.q10.a".localized, optionB: "mbti.q10.b".localized, dimension: .EI),
            MBTIQuestion(id: 11, question: "mbti.q11".localized, optionA: "mbti.q11.a".localized, optionB: "mbti.q11.b".localized, dimension: .EI),
            MBTIQuestion(id: 12, question: "mbti.q12".localized, optionA: "mbti.q12.a".localized, optionB: "mbti.q12.b".localized, dimension: .EI),
            
            // ============ S/N 维度题目 (12题) ============
            MBTIQuestion(id: 13, question: "mbti.q13".localized, optionA: "mbti.q13.a".localized, optionB: "mbti.q13.b".localized, dimension: .SN),
            MBTIQuestion(id: 14, question: "mbti.q14".localized, optionA: "mbti.q14.a".localized, optionB: "mbti.q14.b".localized, dimension: .SN),
            MBTIQuestion(id: 15, question: "mbti.q15".localized, optionA: "mbti.q15.a".localized, optionB: "mbti.q15.b".localized, dimension: .SN),
            MBTIQuestion(id: 16, question: "mbti.q16".localized, optionA: "mbti.q16.a".localized, optionB: "mbti.q16.b".localized, dimension: .SN),
            MBTIQuestion(id: 17, question: "mbti.q17".localized, optionA: "mbti.q17.a".localized, optionB: "mbti.q17.b".localized, dimension: .SN),
            MBTIQuestion(id: 18, question: "mbti.q18".localized, optionA: "mbti.q18.a".localized, optionB: "mbti.q18.b".localized, dimension: .SN),
            MBTIQuestion(id: 19, question: "mbti.q19".localized, optionA: "mbti.q19.a".localized, optionB: "mbti.q19.b".localized, dimension: .SN),
            MBTIQuestion(id: 20, question: "mbti.q20".localized, optionA: "mbti.q20.a".localized, optionB: "mbti.q20.b".localized, dimension: .SN),
            MBTIQuestion(id: 21, question: "mbti.q21".localized, optionA: "mbti.q21.a".localized, optionB: "mbti.q21.b".localized, dimension: .SN),
            MBTIQuestion(id: 22, question: "mbti.q22".localized, optionA: "mbti.q22.a".localized, optionB: "mbti.q22.b".localized, dimension: .SN),
            MBTIQuestion(id: 23, question: "mbti.q23".localized, optionA: "mbti.q23.a".localized, optionB: "mbti.q23.b".localized, dimension: .SN),
            MBTIQuestion(id: 24, question: "mbti.q24".localized, optionA: "mbti.q24.a".localized, optionB: "mbti.q24.b".localized, dimension: .SN),
            
            // ============ T/F 维度题目 (12题) ============
            MBTIQuestion(id: 25, question: "mbti.q25".localized, optionA: "mbti.q25.a".localized, optionB: "mbti.q25.b".localized, dimension: .TF),
            MBTIQuestion(id: 26, question: "mbti.q26".localized, optionA: "mbti.q26.a".localized, optionB: "mbti.q26.b".localized, dimension: .TF),
            MBTIQuestion(id: 27, question: "mbti.q27".localized, optionA: "mbti.q27.a".localized, optionB: "mbti.q27.b".localized, dimension: .TF),
            MBTIQuestion(id: 28, question: "mbti.q28".localized, optionA: "mbti.q28.a".localized, optionB: "mbti.q28.b".localized, dimension: .TF),
            MBTIQuestion(id: 29, question: "mbti.q29".localized, optionA: "mbti.q29.a".localized, optionB: "mbti.q29.b".localized, dimension: .TF),
            MBTIQuestion(id: 30, question: "mbti.q30".localized, optionA: "mbti.q30.a".localized, optionB: "mbti.q30.b".localized, dimension: .TF),
            MBTIQuestion(id: 31, question: "mbti.q31".localized, optionA: "mbti.q31.a".localized, optionB: "mbti.q31.b".localized, dimension: .TF),
            MBTIQuestion(id: 32, question: "mbti.q32".localized, optionA: "mbti.q32.a".localized, optionB: "mbti.q32.b".localized, dimension: .TF),
            MBTIQuestion(id: 33, question: "mbti.q33".localized, optionA: "mbti.q33.a".localized, optionB: "mbti.q33.b".localized, dimension: .TF),
            MBTIQuestion(id: 34, question: "mbti.q34".localized, optionA: "mbti.q34.a".localized, optionB: "mbti.q34.b".localized, dimension: .TF),
            MBTIQuestion(id: 35, question: "mbti.q35".localized, optionA: "mbti.q35.a".localized, optionB: "mbti.q35.b".localized, dimension: .TF),
            MBTIQuestion(id: 36, question: "mbti.q36".localized, optionA: "mbti.q36.a".localized, optionB: "mbti.q36.b".localized, dimension: .TF),
            
            // ============ J/P 维度题目 (12题) ============
            MBTIQuestion(id: 37, question: "mbti.q37".localized, optionA: "mbti.q37.a".localized, optionB: "mbti.q37.b".localized, dimension: .JP),
            MBTIQuestion(id: 38, question: "mbti.q38".localized, optionA: "mbti.q38.a".localized, optionB: "mbti.q38.b".localized, dimension: .JP),
            MBTIQuestion(id: 39, question: "mbti.q39".localized, optionA: "mbti.q39.a".localized, optionB: "mbti.q39.b".localized, dimension: .JP),
            MBTIQuestion(id: 40, question: "mbti.q40".localized, optionA: "mbti.q40.a".localized, optionB: "mbti.q40.b".localized, dimension: .JP),
            MBTIQuestion(id: 41, question: "mbti.q41".localized, optionA: "mbti.q41.a".localized, optionB: "mbti.q41.b".localized, dimension: .JP),
            MBTIQuestion(id: 42, question: "mbti.q42".localized, optionA: "mbti.q42.a".localized, optionB: "mbti.q42.b".localized, dimension: .JP),
            MBTIQuestion(id: 43, question: "mbti.q43".localized, optionA: "mbti.q43.a".localized, optionB: "mbti.q43.b".localized, dimension: .JP),
            MBTIQuestion(id: 44, question: "mbti.q44".localized, optionA: "mbti.q44.a".localized, optionB: "mbti.q44.b".localized, dimension: .JP),
            MBTIQuestion(id: 45, question: "mbti.q45".localized, optionA: "mbti.q45.a".localized, optionB: "mbti.q45.b".localized, dimension: .JP),
            MBTIQuestion(id: 46, question: "mbti.q46".localized, optionA: "mbti.q46.a".localized, optionB: "mbti.q46.b".localized, dimension: .JP),
            MBTIQuestion(id: 47, question: "mbti.q47".localized, optionA: "mbti.q47.a".localized, optionB: "mbti.q47.b".localized, dimension: .JP),
            MBTIQuestion(id: 48, question: "mbti.q48".localized, optionA: "mbti.q48.a".localized, optionB: "mbti.q48.b".localized, dimension: .JP),
        ]
    }
}
