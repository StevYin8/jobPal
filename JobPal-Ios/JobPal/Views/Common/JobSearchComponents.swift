import SwiftUI

struct JobSearchRowIcon: View {
    let symbol: String

    var body: some View {
        Image(systemName: symbol)
            .font(.subheadline.weight(.medium))
            .foregroundStyle(TrackerLayout.blue)
            .frame(width: 34, height: 34)
            .background(TrackerLayout.color("EEF6FF", dark: "203C54"), in: RoundedRectangle(cornerRadius: 10))
            .accessibilityHidden(true)
    }
}

struct JobSearchCompanyMark: View {
    let company: String
    var large = false
    @ScaledMetric(relativeTo: .headline) private var size = 36.0
    @ScaledMetric(relativeTo: .headline) private var largeSize = 59.0

    var body: some View {
        let letter = company.trimmingCharacters(in: .whitespacesAndNewlines).prefix(1).uppercased()
        let tone = Int((letter.unicodeScalars.first?.value ?? 0) % 4)
        let ink = [("075993", "99CFFF"), ("38675B", "A4D5C6"), ("415884", "C8D7FF"), ("53637A", "CBD5E3")][tone]
        let fill = [("E0F0FF", "203C54"), ("EDF4F1", "263F3A"), ("EDF1FB", "263658"), ("F0F2F6", "2B3749")][tone]
        Text(letter)
            .font(large ? .title3.bold() : .subheadline.weight(.semibold))
            .foregroundStyle(TrackerLayout.color(ink.0, dark: ink.1))
            .frame(width: large ? largeSize : size, height: large ? largeSize : size)
            .background(TrackerLayout.color(fill.0, dark: fill.1), in: RoundedRectangle(cornerRadius: large ? 18 : 11))
            .accessibilityHidden(true)
    }
}

struct JobSearchProgress: View {
    let job: Job
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.layoutDirection) private var direction

    private static let labels = ["tracker.design.home.saved", "review.applied", "tracker.design.stage.interview", "tracker.design.analytics.metric.offer", "review.progress.rejected"]

    private var nodeCount: Int { terminal ? 5 : 4 }
    private var history: [ApplicationEvent] { job.applicationEvents }
    private var terminal: Bool { job.detailedStage == .rejected || job.detailedStage == .withdrawn }
    private var reached: Int {
        if let index = Self.index(job.detailedStage) { return index }
        let previous = ApplicationEventReducer.projectedStage(events: history.map { event in
            var event = event
            if let stage = event.stage ?? event.eventType.projectedStage, Self.index(stage) == nil {
                event.stageEffectiveAt = nil
            }
            return event
        }, fallback: job.applicationDate == nil ? .saved : .applied)
        return Self.index(previous) ?? 0
    }

    private static func index(_ stage: ApplicationStage) -> Int? {
        switch stage {
        case .saved: 0
        case .applied, .assessment, .recruiterScreen: 1
        case .groupInterview, .interview, .firstRound, .secondRound, .finalRound: 2
        case .offer: 3
        case .rejected, .withdrawn: nil
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if typeSize.isAccessibilitySize {
                Label { Text(job.trackerStageName) } icon: { Image(systemName: "circle.inset.filled") }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.primaryAccent)
            } else {
                VStack(spacing: 2) {
                    track
                    HStack(alignment: .top, spacing: 0) {
                        ForEach(0..<nodeCount, id: \.self) { index in
                            Text(label(for: index))
                                .font(.caption.weight(isCurrent(index) ? .bold : .medium))
                                .multilineTextAlignment(.center)
                                .foregroundStyle(isComplete(index) ? completed : isCurrent(index) && !terminal ? TrackerLayout.blue :
                                                    isCurrent(index) ? nodeColor(index) : TrackerLayout.label)
                                .frame(maxWidth: .infinity)
                        }
                    }
                }
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.24), value: job.detailedStage)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(job.trackerStageName)
    }

    private var track: some View {
        ZStack {
            GeometryReader { proxy in
                ForEach(1..<nodeCount, id: \.self) { index in
                    connector(to: index, width: proxy.size.width)
                }
            }
            HStack(spacing: 0) {
                ForEach(0..<nodeCount, id: \.self) { index in
                    marker(at: index)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
        .frame(height: 26)
    }

    @ViewBuilder private func marker(at index: Int) -> some View {
        let current = isCurrent(index)
        let marker = ZStack {
            Circle().fill(current ? TrackerLayout.paper : isComplete(index) ? TrackerLayout.panel : TrackerLayout.canvas)
            Circle().strokeBorder(nodeColor(index), lineWidth: current ? 6 : 1.5)
            if isComplete(index) && !current {
                Image(systemName: "checkmark").font(.system(size: 10, weight: .semibold)).foregroundStyle(TrackerLayout.blue)
            }
        }
        .frame(width: 22, height: 22)
        .background {
            Circle().fill(nodeColor(index).opacity(0.15)).frame(width: 28, height: 28).opacity(current ? 1 : 0)
        }
        if #available(iOS 17.0, *), !reduceMotion {
            marker.keyframeAnimator(initialValue: 1.0, trigger: job.detailedStage) { view, scale in
                view.scaleEffect(current ? scale : 1)
            } keyframes: { _ in
                MoveKeyframe(0.75)
                CubicKeyframe(1.23, duration: 0.20)
                CubicKeyframe(1, duration: 0.22)
            }
        } else {
            marker
        }
    }

    private func connector(to index: Int, width: CGFloat) -> some View {
        let spacing = width / CGFloat(nodeCount)
        let split = index == 4
        let gap: CGFloat = split ? 8 : 0
        let left = (CGFloat(index) - 0.5) * spacing + gap
        let right = (CGFloat(index) + 0.5) * spacing - gap
        let rtl = direction == .rightToLeft
        return Path { path in
            path.move(to: CGPoint(x: rtl ? width - left : left, y: 13))
            path.addLine(to: CGPoint(x: rtl ? width - right : right, y: 13))
        }
        .stroke(split ? TrackerLayout.color("AEBED0", dark: "788EA6") :
                    index <= reached ? TrackerLayout.blue : trackColor,
                style: StrokeStyle(lineWidth: 1.5, dash: split ? [2, 2] : []))
    }

    private var completed: Color { TrackerLayout.label }
    private var trackColor: Color { TrackerLayout.color("D6E0EC", dark: "4B6078") }

    private func label(for index: Int) -> String {
        index == 4 && job.detailedStage == .withdrawn ? job.detailedStage.displayName : Self.labels[index].localized
    }

    private func isCurrent(_ index: Int) -> Bool {
        terminal ? index == 4 : index == reached
    }

    private func isComplete(_ index: Int) -> Bool {
        index < reached || (index == reached && terminal)
    }

    private func nodeColor(_ index: Int) -> Color {
        if isCurrent(index) {
            if !terminal { return TrackerLayout.accent }
            return job.detailedStage == .withdrawn ? TrackerLayout.label : TrackerLayout.color("A93D4E", dark: "FFABB7")
        }
        return isComplete(index) ? TrackerLayout.panel : trackColor
    }
}

extension Job {
    @MainActor var trackerStageName: String {
        if let workflow = CustomWorkflowManager.shared.workflow(id: customWorkflowID),
           let stage = workflow.stages.first(where: { $0.id == customStageID }) {
            return stage.name
        }
        return detailedStage.displayName
    }
}

struct JobSearchAppointment: View {
    let date: Date
    let title: String
    let subtitle: String
    let time: String
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10)) : AnyLayout(HStackLayout(spacing: 12))
        layout {
            VStack(spacing: 2) {
                Text(date.formatted(.dateTime.month(.abbreviated))).font(.caption2)
                Text(date.formatted(.dateTime.day())).font(.title.bold()).monospacedDigit()
                Text(date.formatted(.dateTime.weekday(.abbreviated))).font(.caption2)
            }
            .foregroundStyle(TrackerLayout.blue)
            .padding(.horizontal, 4)
            .frame(minWidth: 58, minHeight: 75)
            .background(TrackerLayout.canvas, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(TrackerLayout.divider))
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline).foregroundStyle(TrackerLayout.ink)
                if !subtitle.isEmpty { Text(subtitle).font(.caption).foregroundStyle(TrackerLayout.label) }
                Label(time, systemImage: "clock").font(.footnote.weight(.medium)).monospacedDigit().foregroundStyle(TrackerLayout.blue)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            TrackerChevron()
        }
        .padding(8)
        .padding(.trailing, 4)
        .frame(minHeight: 98)
        .background(TrackerLayout.panel, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(TrackerLayout.panelBorder))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

struct JobSearchSections<Option: Hashable>: View {
    let options: [Option]
    @Binding var selection: Option
    let title: (Option) -> String
    var identifierPrefix: String? = nil
    var scrollAtAccessibilitySize = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Group {
            if scrollAtAccessibilitySize {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 0) { controls }
                }
            } else if typeSize.isAccessibilitySize {
                VStack(spacing: 0) { controls }
            } else {
                HStack(spacing: 0) { controls }
            }
        }
        .padding(3)
        .background(TrackerLayout.control, in: RoundedRectangle(cornerRadius: 15))
    }

    private var controls: some View {
            ForEach(Array(options.enumerated()), id: \.element) { index, option in
                let active = option == selection
                Button {
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.22)) { selection = option }
                } label: {
                    Text(title(option))
                        .font(.footnote.weight(active ? .semibold : .medium))
                        .foregroundStyle(active ? TrackerLayout.blue : TrackerLayout.label)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, scrollAtAccessibilitySize ? 10 : 2)
                        .frame(maxWidth: .infinity, minHeight: 38)
                        .background(active ? TrackerLayout.paper : .clear, in: RoundedRectangle(cornerRadius: 12))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(active ? .isSelected : [])
                .accessibilityIdentifier(identifierPrefix.map { "\($0).\(index)" } ?? "")
            }
    }
}


struct TrackerStageTag: View {
    let job: Job

    private var palette: (String, String, String, String) {
        switch job.status {
        case .interviewing: ("E9EDFF", "28375A", "3E50A9", "BDCAFF")
        case .wishlist: ("F0EAFE", "3B3053", "6945A0", "E0CCFF")
        case .offer: ("E1F4F2", "19433E", "17635E", "A4ECE0")
        case .rejected: ("FFF0DC", "473628", "864516", "FFD5A6")
        default: ("E5F0FF", "1C3658", "075AC9", "86BAFF")
        }
    }
    var body: some View {
        Text(job.trackerStageName)
            .font(.caption.weight(.semibold))
            .foregroundStyle(TrackerLayout.color(palette.2, dark: palette.3))
            .padding(.horizontal, 8).padding(.vertical, 4)
            .background(TrackerLayout.color(palette.0, dark: palette.1), in: RoundedRectangle(cornerRadius: 8))
    }
}
