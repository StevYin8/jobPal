//
//  JobIntention.swift
//  JobPal
//
//  求职意向模型 - 用于存储用户的求职岗位和期望薪资
//

import Foundation

struct JobIntention: Identifiable, Codable, Equatable {
    var id: UUID
    var position: String       // 岗位名称
    var expectedSalary: String // 期望薪资
    var createdAt: Date
    
    init(id: UUID = UUID(), position: String, expectedSalary: String, createdAt: Date = Date()) {
        self.id = id
        self.position = position
        self.expectedSalary = expectedSalary
        self.createdAt = createdAt
    }
    
    /// 创建空的求职意向
    static func empty() -> JobIntention {
        JobIntention(position: "", expectedSalary: "")
    }
    
    /// 检查是否有效（岗位名称不为空）
    var isValid: Bool {
        !position.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}
