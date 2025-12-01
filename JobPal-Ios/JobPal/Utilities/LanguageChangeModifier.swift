//
//  LanguageChangeModifier.swift
//  JobPal
//
//  View modifier to handle language changes
//

import SwiftUI

// ViewModifier 用于监听语言变化并刷新视图
struct LanguageChangeModifier: ViewModifier {
    @State private var refreshID = UUID()
    
    func body(content: Content) -> some View {
        content
            .id(refreshID)
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("LanguageChanged"))) { _ in
                // 当语言变化时，更新 ID 以强制视图重新渲染
                refreshID = UUID()
            }
    }
}

// 扩展 View，方便使用
extension View {
    func refreshOnLanguageChange() -> some View {
        self.modifier(LanguageChangeModifier())
    }
}

