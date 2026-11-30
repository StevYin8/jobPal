import UIKit
import CloudKit
import BackgroundTasks
import UserNotifications

class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    
    // 后台任务标识符
    private let backgroundTaskIdentifier = "com.jobpal.app.sync"
    
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        
        // 注册远程通知（用于 CloudKit 实时同步）
        UNUserNotificationCenter.current().delegate = self
        if TrackerFeatureFlags.cloudSync { registerForRemoteNotifications(application) }
        
        // 注册后台任务
        if TrackerFeatureFlags.cloudSync { registerBackgroundTasks() }
        
        return true
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler(notification.request.identifier.hasPrefix("next-action.") ? [.banner, .list, .sound] : [])
    }
    
    // MARK: - 远程通知注册
    private func registerForRemoteNotifications(_ application: UIApplication) {
        // 注册静默推送通知
        application.registerForRemoteNotifications()
    }
    
    // MARK: - 远程通知处理
    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        print("☁️ 远程通知注册成功")
    }
    
    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        print("☁️ 远程通知注册失败: \(error.localizedDescription)")
    }
    
    /// 处理静默推送通知（CloudKit 数据变更触发）
    func application(_ application: UIApplication, didReceiveRemoteNotification userInfo: [AnyHashable: Any], fetchCompletionHandler completionHandler: @escaping (UIBackgroundFetchResult) -> Void) {
        
        // 检查是否是 CloudKit 通知
        guard let notification = CKNotification(fromRemoteNotificationDictionary: userInfo) else {
            completionHandler(.noData)
            return
        }
        
        print("☁️ 收到 CloudKit 通知: \(notification.notificationType)")
        
        // 检查 iCloud 同步是否启用
        let iCloudSyncEnabled = UserDefaults.standard.bool(forKey: "iCloudSyncEnabled")
        guard TrackerFeatureFlags.cloudSync, iCloudSyncEnabled else {
            completionHandler(.noData)
            return
        }
        
        // 处理同步
        CloudKitSyncManager.shared.handleRemoteNotification(userInfo: userInfo, completion: completionHandler)
    }
    
    // MARK: - 后台任务注册
    private func registerBackgroundTasks() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: backgroundTaskIdentifier, using: nil) { task in
            self.handleBackgroundSync(task: task as! BGAppRefreshTask)
        }
    }
    
    /// 处理后台同步任务
    private func handleBackgroundSync(task: BGAppRefreshTask) {
        // 检查 iCloud 同步是否启用
        let iCloudSyncEnabled = UserDefaults.standard.bool(forKey: "iCloudSyncEnabled")
        guard TrackerFeatureFlags.cloudSync, iCloudSyncEnabled else {
            task.setTaskCompleted(success: true)
            return
        }
        
        // 设置过期处理
        task.expirationHandler = {
            task.setTaskCompleted(success: false)
        }
        
        // 执行后台同步
        CloudKitSyncManager.shared.performBackgroundSync { success in
            task.setTaskCompleted(success: success)
            
            // 调度下一次后台任务
            self.scheduleBackgroundSync()
        }
    }
    
    /// 调度后台同步任务
    func scheduleBackgroundSync() {
        guard TrackerFeatureFlags.cloudSync else { return }
        let request = BGAppRefreshTaskRequest(identifier: backgroundTaskIdentifier)
        // 最早 15 分钟后执行（系统会智能调度）
        request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        
        do {
            try BGTaskScheduler.shared.submit(request)
            print("☁️ 后台同步任务已调度")
        } catch {
            print("☁️ 后台同步任务调度失败: \(error.localizedDescription)")
        }
    }
    
    // MARK: - 应用生命周期
    func applicationDidEnterBackground(_ application: UIApplication) {
        // 进入后台时调度下一次同步
        let iCloudSyncEnabled = UserDefaults.standard.bool(forKey: "iCloudSyncEnabled")
        if TrackerFeatureFlags.cloudSync, iCloudSyncEnabled {
            scheduleBackgroundSync()
        }
    }
}
