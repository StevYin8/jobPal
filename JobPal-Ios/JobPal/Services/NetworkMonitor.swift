//
//  NetworkMonitor.swift
//  JobPal
//
//  网络状态监控服务 - 监听网络连接状态变化
//

import Foundation
import Network
import Combine

class NetworkMonitor: ObservableObject {
    static let shared = NetworkMonitor()
    
    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "NetworkMonitor")
    
    /// 当前是否有网络连接
    @Published var isConnected: Bool = true
    
    /// 网络连接类型
    @Published var connectionType: ConnectionType = .unknown
    
    /// 网络是否刚恢复（用于触发重试等操作）
    @Published var didReconnect: Bool = false
    
    enum ConnectionType {
        case wifi
        case cellular
        case ethernet
        case unknown
    }
    
    private init() {
        startMonitoring()
    }
    
    deinit {
        stopMonitoring()
    }
    
    private func startMonitoring() {
        monitor.pathUpdateHandler = { [weak self] path in
            DispatchQueue.main.async {
                guard let self = self else { return }
                
                let wasConnected = self.isConnected
                self.isConnected = path.status == .satisfied
                
                // 更新连接类型
                if path.usesInterfaceType(.wifi) {
                    self.connectionType = .wifi
                } else if path.usesInterfaceType(.cellular) {
                    self.connectionType = .cellular
                } else if path.usesInterfaceType(.wiredEthernet) {
                    self.connectionType = .ethernet
                } else {
                    self.connectionType = .unknown
                }
                
                // 检测网络恢复
                if !wasConnected && self.isConnected {
                    self.didReconnect = true
                    // 发送网络恢复通知
                    NotificationCenter.default.post(name: .networkDidReconnect, object: nil)
                    
                    // 短暂延迟后重置 didReconnect 标志
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                        self.didReconnect = false
                    }
                }
                
                // 检测网络断开
                if wasConnected && !self.isConnected {
                    NotificationCenter.default.post(name: .networkDidDisconnect, object: nil)
                }
            }
        }
        
        monitor.start(queue: queue)
    }
    
    private func stopMonitoring() {
        monitor.cancel()
    }
    
    /// 手动检查当前网络状态
    func checkConnection() -> Bool {
        return isConnected
    }
}

// MARK: - Notification Names
extension Notification.Name {
    /// 网络恢复连接通知
    static let networkDidReconnect = Notification.Name("networkDidReconnect")
    /// 网络断开连接通知
    static let networkDidDisconnect = Notification.Name("networkDidDisconnect")
}









