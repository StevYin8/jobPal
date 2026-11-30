import SwiftUI

/// 同一套 JoJo 形象用于欢迎、提醒和空状态，避免逐页复制插画布局。
enum JoJoPose: String {
    case welcome = "JoJoWelcome"
    case search = "JoJoSearch"
    case thinking = "JoJoThinking"
    case cheer = "JoJoCheer"
    case rest = "JoJoRest"
}

struct JoJoIllustration: View {
    let pose: JoJoPose
    var size: CGFloat = 112

    var body: some View {
        Image(pose.rawValue)
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

struct JoJoCompanionCard: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let pose: JoJoPose
    let title: String
    let message: String
    let actionTitle: String
    let action: () -> Void

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 12) {
                    JoJoIllustration(pose: pose, size: 72)
                    content
                }
            } else {
                HStack(alignment: .center, spacing: 12) {
                    JoJoIllustration(pose: pose, size: 88)
                    content
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.jojoSurface)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.headline)
                .foregroundStyle(Color.primaryText)
                .fixedSize(horizontal: false, vertical: true)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(Color.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            Button(action: action) {
                Text(actionTitle)
                    .foregroundStyle(Color.primaryButtonText)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(nil)
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.leading)
                    .frame(minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
            .tint(.primaryAccent)
        }
    }
}

// 语义底色随系统外观变化，白色肚皮保留素材本身的不透明区域。
extension Color {
    static var jojoSurface: Color {
        Color(UIColor { traits in
            traits.userInterfaceStyle == .dark ? UIColor(hex: "203C54") : UIColor(hex: "E4F3FF")
        })
    }
}
