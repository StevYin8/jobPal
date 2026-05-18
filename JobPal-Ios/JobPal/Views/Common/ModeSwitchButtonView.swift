import SwiftUI

struct ModeSwitchButtonView: View {
    @EnvironmentObject var dataManager: DataManager

    var body: some View {
        Button(action: toggleMode) {
            HStack(spacing: 5) {
                Image(systemName: dataManager.currentMode == .standard ? "building.columns" : "house.fill")
                    .font(.system(size: 13, weight: .semibold))
                Text(dataManager.currentMode == .standard ? "公" : "职")
                    .font(.system(size: 13, weight: .bold))
            }
            .foregroundColor(.white)
            .frame(width: 44, height: 44)
            .background(backgroundColor)
            .cornerRadius(12)
        }
    }

    private var backgroundColor: Color {
        dataManager.currentMode == .standard ? Color(hex: "B42318") : Color(hex: "0088FF")
    }

    private func toggleMode() {
        dataManager.switchMode(to: dataManager.currentMode == .standard ? .publicTrack : .standard)
    }
}
