import SwiftUI

struct DashboardInterviewWindow: View {
    let interview: Interview
    @ScaledMetric(relativeTo: .largeTitle) private var timeSize = 52.0

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("tracker.design.home.upcoming".localized, systemImage: "calendar")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color(hex: "D7EAFF"))
            Text(interview.startTime)
                .font(.system(size: timeSize, weight: .medium, design: .serif))
                .tracking(-1.8)
                .monospacedDigit()
                .accessibilityAddTraits(.isHeader)
            Text([date, interview.companyName, interview.typeDisplayName].filter { !$0.isEmpty }.joined(separator: " · "))
                .font(.subheadline)
                .foregroundStyle(Color(hex: "E3EFFF"))
                .fixedSize(horizontal: false, vertical: true)
            Label("tracker.design.home.interview".localized, systemImage: "arrow.up.right")
                .font(.footnote.weight(.semibold))
                .padding(.top, 6)
        }
        .multilineTextAlignment(.leading)
        .foregroundStyle(.white)
        .accessibilityElement(children: .combine)
    }

    private var date: String {
        Calendar.current.isDateInToday(interview.date)
            ? "tracker.design.today".localized
            : interview.date.formatted(.dateTime.month().day())
    }
}

struct DashboardQuietWindow: View {
    let hasRecords: Bool
    let addRecord: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text((hasRecords ? "review.no.interview" : "jojo.empty.title").localized)
                .font(.title3.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("tracker.home.quietTitle")
            if !hasRecords {
                Text("jojo.empty.message".localized)
                    .font(.subheadline)
                    .foregroundStyle(TrackerLayout.label)
                Button(action: addRecord) {
                    Label("review.jobs.add".localized, systemImage: "plus")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(TrackerLayout.blue)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("tracker.empty.add")
            }
        }
        .foregroundStyle(TrackerLayout.ink)
        .fixedSize(horizontal: false, vertical: true)
    }
}

struct DashboardWindowSurface: ViewModifier {
    static let scrollSpace = "dashboard.scroll"

    let isInterview: Bool
    let viewportHeight: CGFloat
    let canAnimate: Bool

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var visiblePosition: CGFloat?
    @State private var restingPosition: CGFloat?

    func body(content: Content) -> some View {
        let frame = RoundedRectangle(cornerRadius: 22)
        let showsArtwork = !typeSize.isAccessibilitySize
        content
            .padding(18)
            .padding(.trailing, showsArtwork ? (isInterview ? 103 : 96) : 0)
            .frame(maxWidth: .infinity, minHeight: isInterview ? 184 : 125, alignment: .leading)
            .background {
                DashboardWindowArtwork(
                    isInterview: isInterview,
                    showsArtwork: showsArtwork,
                    playsMotion: showsArtwork && !reduceMotion && scenePhase == .active && canAnimate &&
                        visiblePosition != nil && visiblePosition == restingPosition
                )
            }
            .clipShape(frame)
            .overlay {
                frame.strokeBorder(TrackerLayout.color("0B4684", dark: "C5E2FF")
                    .opacity(isInterview ? 0.14 : 0.11))
            }
            .contentShape(frame)
            .onGeometryChange(for: CGFloat?.self) { geometry in
                let bounds = geometry.frame(in: .named(Self.scrollSpace))
                let visibleHeight = min(bounds.maxY, viewportHeight) - max(bounds.minY, 0)
                guard bounds.height > 0, visibleHeight >= min(bounds.height * 0.65, viewportHeight) else {
                    return nil
                }
                return bounds.minY.rounded()
            } action: { position in
                visiblePosition = position
            }
            .task(id: visiblePosition) {
                restingPosition = nil
                guard let visiblePosition else { return }
                // Wait for scrolling or deceleration to settle before resuming the light.
                try? await Task.sleep(for: .milliseconds(180))
                if !Task.isCancelled { restingPosition = visiblePosition }
            }
    }
}

private struct DashboardWindowArtwork: View {
    let isInterview: Bool
    let showsArtwork: Bool
    let playsMotion: Bool

    var body: some View {
        let light = TrackerLayout.color(isInterview ? "23598B" : "EBF5FF", dark: isInterview ? "24517B" : "223C55")
        let shade = TrackerLayout.color(isInterview ? "142E53" : "D6E9FC", dark: isInterview ? "101F39" : "192B43")
        LinearGradient(colors: [isInterview ? shade : light, isInterview ? light : shade],
                       startPoint: .leading, endPoint: .bottomTrailing)
            .overlay(alignment: .trailing) {
                if showsArtwork {
                    GeometryReader { geometry in
                        let width = min(geometry.size.width * 0.35, 142)
                        let height = min(geometry.size.height - 16, 157)
                        ZStack(alignment: .bottom) {
                            window
                            DashboardWindowLight(playsMotion: playsMotion)
                            JoJoIllustration(pose: isInterview ? .welcome : .rest, size: min(width * 0.70, height * 0.76))
                                .padding(.bottom, 4)
                        }
                        .frame(width: width, height: height)
                        .clipped()
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
                        .padding(.trailing, 11)
                    }
                    .overlay { paperGrain }
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private var window: some View {
        Canvas { context, size in
            let width = size.width
            let height = size.height
            let left = width * 0.12
            let right = width * 0.88
            let top = height * 0.05
            let sill = height * 0.88
            let shoulder = height * 0.36
            var opening = Path()
            opening.move(to: CGPoint(x: left, y: sill))
            opening.addLine(to: CGPoint(x: left, y: shoulder))
            opening.addQuadCurve(to: CGPoint(x: width / 2, y: top),
                                 control: CGPoint(x: left, y: top))
            opening.addQuadCurve(to: CGPoint(x: right, y: shoulder),
                                 control: CGPoint(x: right, y: top))
            opening.addLine(to: CGPoint(x: right, y: sill))
            opening.closeSubpath()

            let sky = Color(hex: isInterview ? "9DC9E7" : "E7F5FB")
            let horizon = Color(hex: isInterview ? "4B88B3" : "AFD8ED")
            context.fill(opening, with: .linearGradient(Gradient(colors: [sky, horizon]),
                startPoint: CGPoint(x: width / 2, y: top), endPoint: CGPoint(x: width / 2, y: sill)))

            var landscape = context
            landscape.clip(to: opening)
            landscape.fill(Path(ellipseIn: CGRect(x: width * 0.57, y: height * 0.20,
                                                   width: height * 0.19, height: height * 0.19)),
                           with: .color(Color(hex: "FFF8DF").opacity(0.88)))
            for layer in 0..<3 {
                let ridge = height * (0.52 + Double(layer) * 0.11)
                var hills = Path()
                hills.move(to: CGPoint(x: 0, y: ridge + height * 0.12))
                hills.addCurve(to: CGPoint(x: width, y: ridge - height * 0.12),
                               control1: CGPoint(x: width * 0.40, y: ridge - height * 0.26),
                               control2: CGPoint(x: width * 0.58, y: ridge + height * 0.24))
                hills.addLine(to: CGPoint(x: width, y: sill))
                hills.addLine(to: CGPoint(x: 0, y: sill))
                hills.closeSubpath()
                landscape.fill(hills, with: .color(Color(hex: isInterview ? "275786" : "689CC0").opacity(0.24)))
            }

            context.stroke(opening, with: .color(.white.opacity(isInterview ? 0.45 : 0.74)), lineWidth: 1)
            var ledge = Path()
            ledge.move(to: CGPoint(x: width * 0.04, y: sill))
            ledge.addLine(to: CGPoint(x: width * 0.96, y: sill))
            context.stroke(ledge, with: .color(.white.opacity(0.48)), style: StrokeStyle(lineWidth: 1, lineCap: .round))
        }
    }

    private var paperGrain: some View {
        Canvas { context, size in
            var highlights = Path()
            var shadows = Path()
            for index in 0..<1_600 {
                let x = size.width * Double((index * 383) % 1601) / 1601
                let y = size.height * Double((index * index * 109 + index * 137) % 1601) / 1601
                let fiber = CGRect(x: x, y: y, width: index.isMultiple(of: 3) ? 1.4 : 0.7, height: 0.6)
                if index.isMultiple(of: 2) { highlights.addEllipse(in: fiber) }
                else { shadows.addEllipse(in: fiber) }
            }
            context.fill(highlights, with: .color(.white.opacity(0.18)))
            context.fill(shadows, with: .color(Color(hex: "102943").opacity(0.13)))
        }
    }
}

private struct DashboardWindowLight: View {
    let playsMotion: Bool
    @State private var startedAt: Date?
    @State private var elapsed: TimeInterval = 0

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 24, paused: !playsMotion)) { context in
            let time = elapsed + (startedAt.map { max(0, context.date.timeIntervalSince($0)) } ?? 0)
            let phase = 2 * Double.pi * time / 18
            let strength = 0.17 + 0.09 * sin(phase)
            RoundedRectangle(cornerRadius: 8)
                .fill(.linearGradient(
                    stops: [.init(color: .clear, location: 0.15),
                            .init(color: Color(hex: "F8F0D9").opacity(strength), location: 0.49),
                            .init(color: .clear, location: 0.80)],
                    startPoint: .leading, endPoint: .trailing
                ))
                .rotationEffect(.degrees(25))
                .offset(x: 23 * sin(phase), y: -8)
                .mask {
                    LinearGradient(stops: [.init(color: .clear, location: 0),
                                           .init(color: .black, location: 0.18),
                                           .init(color: .black, location: 0.80),
                                           .init(color: .clear, location: 1)],
                                   startPoint: .top, endPoint: .bottom)
                }
        }
        .onAppear { updateClock(playsMotion) }
        .onChange(of: playsMotion, perform: updateClock)
        .onDisappear { updateClock(false) }
    }

    private func updateClock(_ running: Bool) {
        if running {
            if startedAt == nil { startedAt = .now }
        } else if let startedAt {
            elapsed += max(0, Date.now.timeIntervalSince(startedAt))
            self.startedAt = nil
        }
    }
}
