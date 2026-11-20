import XCTest

extension XCUIApplication {
    /// UIKit may expose a tab's localized title without the SF Symbol identifier
    /// after relaunch. Match either real accessibility representation in the tab bar.
    @MainActor
    func trackerTab(_ identifier: String) -> XCUIElement {
        let titles: [String: [String]] = [
            "house.fill": ["首页", "Home"],
            "envelope.fill": ["邮件", "Mail"],
            "chart.pie.fill": ["数据", "Analytics"],
            "person.fill": ["我的", "Profile"]
        ]
        return tabBars.buttons.matching(NSPredicate(
            format: "identifier == %@ OR label IN %@", identifier, titles[identifier] ?? []
        )).firstMatch
    }
}
