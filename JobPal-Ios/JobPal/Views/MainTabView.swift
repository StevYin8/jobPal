import SwiftUI

struct MainTabView: View {
    @StateObject private var navigationCoordinator = NavigationCoordinator.shared
    @EnvironmentObject var themeManager: ThemeManager
    @EnvironmentObject var dataManager: DataManager
    @ObservedObject private var mailManager = MailTrackingManager.shared
    @StateObject private var aiChatViewModel = AIChatViewModel()
    
    var body: some View {
        TabView(selection: $navigationCoordinator.selectedTab) {
            NavigationView {
                DashboardView()
            }
            .tabItem {
                Image(systemName: "house.fill")
                Text(LocalizedStrings.tabHome.localized)
            }
            .tag(0)

            if TrackerFeatureFlags.emailConnections {
                NavigationView {
                    MailInboxView()
                }
                .tabItem {
                    Label("mail.tab".localized, systemImage: "envelope.fill")
                }
                .badge(mailManager.pendingCandidates.count)
                .tag(NavigationCoordinator.mailTab)
            }

            if TrackerFeatureFlags.explore {
                NavigationView { JobExploreView() }
                    .tabItem {
                        Image(systemName: "magnifyingglass")
                        Text(LocalizedStrings.tabExplore.localized)
                    }
                    .tag(1)
            }

            if TrackerFeatureFlags.aiChat {
                NavigationView { AIChatView(viewModel: aiChatViewModel) }
                    .tabItem {
                        Image(systemName: "sparkles")
                        Text(LocalizedStrings.tabAI.localized)
                    }
                    .tag(2)
            }
            
            NavigationView {
                AnalyticsViewNew(selectedTab: $navigationCoordinator.selectedTab)
            }
            .tabItem {
                Image(systemName: "chart.pie.fill")
                Text(LocalizedStrings.tabAnalytics.localized)
            }
            .tag(3)
            
            NavigationView {
                ProfileView()
            }
            .tabItem {
                Image(systemName: "person.fill")
                Text(LocalizedStrings.tabProfile.localized)
            }
            .tag(4)
        }
        .accentColor(dataManager.currentMode == .publicTrack ? Color.modeAccent : .primary)
        .preferredColorScheme(themeManager.preferredColorScheme)
        .navigationViewStyle(StackNavigationViewStyle()) // 强制在iPad上使用堆栈导航样式
        .refreshOnLanguageChange()
        .onAppear {
            navigationCoordinator.selectedTab = NavigationCoordinator.migratedTab(navigationCoordinator.selectedTab)
            updateTabBarAppearance()
        }
        .onChange(of: themeManager.colorSchemeOption) { _ in
            updateTabBarAppearance()
        }
    }
    
    private func updateTabBarAppearance() {
        let appearance = UITabBarAppearance()
        appearance.configureWithOpaqueBackground()
        
        // 根据当前主题设置TabBar背景色
        if themeManager.colorSchemeOption == .dark {
            appearance.backgroundColor = UIColor(hex: "1C1C1E")
        } else if themeManager.colorSchemeOption == .light {
            appearance.backgroundColor = UIColor.white
        } else {
            // 跟随系统
            appearance.backgroundColor = UIColor.systemBackground
        }
        
        UITabBar.appearance().standardAppearance = appearance
        UITabBar.appearance().scrollEdgeAppearance = appearance
        
        // 设置全局状态栏样式
        if themeManager.colorSchemeOption == .dark {
            UIApplication.shared.statusBarStyle = .lightContent
        } else if themeManager.colorSchemeOption == .light {
            UIApplication.shared.statusBarStyle = .default
        } else {
            // 跟随系统
            UIApplication.shared.statusBarStyle = .default
        }
    }
}

struct MainTabView_Previews: PreviewProvider {
    static var previews: some View {
        MainTabView()
            .environmentObject(DataManager())
            .environmentObject(ThemeManager.shared)
            .environmentObject(LanguageManager.shared)
    }
}

// 用于将十六进制颜色转换为Color的扩展
extension Color {
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 3: // RGB (12-bit)
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6: // RGB (24-bit)
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8: // ARGB (32-bit)
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            (a, r, g, b) = (255, 0, 0, 0)
        }
        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue: Double(b) / 255,
            opacity: Double(a) / 255
        )
    }
    
    // 常用主题颜色定义 - 支持暗黑模式
    static var background: Color {
        Color(UIColor { traitCollection in
            traitCollection.userInterfaceStyle == .dark
                ? UIColor(hex: "000000")
                : UIColor(hex: "F7F7F7")
        })
    }
    
    static var secondaryBackground: Color {
        Color(UIColor { traitCollection in
            traitCollection.userInterfaceStyle == .dark
                ? UIColor(hex: "1C1C1E")
                : UIColor(hex: "FFFFFF")
        })
    }
    
    static var tertiaryBackground: Color {
        Color(UIColor { traitCollection in
            traitCollection.userInterfaceStyle == .dark
                ? UIColor(hex: "2C2C2E")
                : UIColor(hex: "F5F5F5")
        })
    }

    static var surfaceMuted: Color {
        Color(UIColor { traitCollection in
            traitCollection.userInterfaceStyle == .dark
                ? UIColor(hex: "2C2C2E")
                : UIColor(hex: "F5F5F5")
        })
    }

    static var surfaceSubtle: Color {
        Color(UIColor { traitCollection in
            traitCollection.userInterfaceStyle == .dark
                ? UIColor(hex: "2C2C2E")
                : UIColor(hex: "F8F8F8")
        })
    }

    static var inputBackground: Color {
        Color(UIColor { traitCollection in
            traitCollection.userInterfaceStyle == .dark
                ? UIColor(hex: "1C1C1E")
                : UIColor(hex: "FFFFFF")
        })
    }

    static var successBackground: Color {
        Color(UIColor { traitCollection in
            traitCollection.userInterfaceStyle == .dark
                ? UIColor(hex: "163826")
                : UIColor(hex: "ECFDF5")
        })
    }

    static var warningBackground: Color {
        Color(UIColor { traitCollection in
            traitCollection.userInterfaceStyle == .dark
                ? UIColor(hex: "3A2A18")
                : UIColor(hex: "FFF7ED")
        })
    }
    
    static var cardBackground: Color {
        Color(UIColor { traitCollection in
            traitCollection.userInterfaceStyle == .dark
                ? UIColor(hex: "1C1C1E")
                : UIColor(hex: "FFFFFF")
        })
    }
    
    static var primaryText: Color {
        Color(UIColor { traitCollection in
            traitCollection.userInterfaceStyle == .dark
                ? UIColor(hex: "FFFFFF")
                : UIColor(hex: "000000")
        })
    }
    
    static var secondaryText: Color {
        Color(UIColor { traitCollection in
            traitCollection.userInterfaceStyle == .dark
                ? UIColor(hex: "98989D")
                : UIColor(hex: "666666")
        })
    }
    
    static var tertiaryText: Color {
        Color(UIColor { traitCollection in
            traitCollection.userInterfaceStyle == .dark
                ? UIColor(hex: "636366")
                : UIColor(hex: "999999")
        })
    }
    
    static var primaryAccent: Color { modeAccent }
    static var secondaryAccent: Color { modeAccent }
    static var modeAccent: Color {
        DataManager.shared.currentMode == .publicTrack ? Color(hex: "B42318") : Color(hex: "0088FF")
    }
    
    static let success = Color(hex: "4CAF50")
    static let error = Color(hex: "F44336")
    static let warning = Color(hex: "FF9800")
    
    static var divider: Color {
        Color(UIColor { traitCollection in
            traitCollection.userInterfaceStyle == .dark
                ? UIColor(hex: "38383A")
                : UIColor(hex: "E5E5E5")
        })
    }
}

// UIColor 扩展，用于支持十六进制颜色
extension UIColor {
    convenience init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 3: // RGB (12-bit)
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6: // RGB (24-bit)
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8: // ARGB (32-bit)
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            (a, r, g, b) = (255, 0, 0, 0)
        }
        self.init(
            red: CGFloat(r) / 255,
            green: CGFloat(g) / 255,
            blue: CGFloat(b) / 255,
            alpha: CGFloat(a) / 255
        )
    }
} 
