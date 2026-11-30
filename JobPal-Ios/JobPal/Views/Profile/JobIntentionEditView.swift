import SwiftUI

/// 求职意向在本机编辑；选择器只修改草稿，确认保存后才写入个人资料。
struct JobIntentionEditView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ObservedObject private var profileManager = UserProfileManager.shared
    @State private var draft: JobIntention
    @State private var minimumSalaryText: String
    @State private var maximumSalaryText: String
    @State private var avatarDraft: Data?
    @State private var loadingAvatar = false
    private let original: JobIntention
    private let originalAvatar: Data?
    @State private var showingDiscard = false
    @State private var showsSalary = false
    @State private var showsAdvanced = false

    init() {
        let intention = UserProfileManager.shared.jobIntention ?? .empty()
        original = intention
        let avatar = UserProfileManager.shared.avatarData
        originalAvatar = avatar
        _avatarDraft = State(initialValue: avatar)
        _draft = State(initialValue: intention)
        _minimumSalaryText = State(initialValue: String(intention.salaryRange.min))
        _maximumSalaryText = State(initialValue: String(intention.salaryRange.max))
    }

    private var hasIntentionChanges: Bool {
        draft != original || minimumSalaryText != String(original.salaryRange.min) || maximumSalaryText != String(original.salaryRange.max)
    }
    private var hasChanges: Bool { hasIntentionChanges || avatarDraft != originalAvatar }
    private var salaryRange: SalaryRange? {
        guard let min = Int(minimumSalaryText), let max = Int(maximumSalaryText) else { return nil }
        return SalaryRange(min: min, max: max)
    }
    private var validSalary: Bool {
        guard let salaryRange else { return false }
        return salaryRange.min >= 0 && salaryRange.max >= salaryRange.min
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                TrackerAvatarEditor(data: $avatarDraft, isLoading: $loadingAvatar)
                TrackerSectionHeading(title: "tracker.design.intention.title".localized) {}
                VStack(alignment: .leading, spacing: 0) {
                    intentionRow {
                        VStack(alignment: .leading, spacing: 5) {
                            Text("job.intention.position".localized).font(.footnote.weight(.semibold)).foregroundStyle(TrackerLayout.label)
                            TextField("job.intention.position.placeholder".localized, text: $draft.position)
                                .accessibilityIdentifier("tracker.intention.position")
                        }
                    }
                    intentionRow {
                        NavigationLink {
                            IntentionOptionsView(title: "job.intention.cities".localized, options: JobIntentionPresets.cities,
                                                 selection: $draft.workCities, maximum: JobIntentionPresets.maxCities)
                        } label: { selectionLabel("job.intention.cities".localized, values: draft.workCities) }
                        .accessibilityIdentifier("tracker.intention.cities")
                    }
                    intentionRow {
                        VStack(alignment: .leading, spacing: 7) {
                            Button { showsSalary.toggle() } label: {
                                selectionLabel("job.intention.salary".localized,
                                               values: [salaryRange?.displayText ?? "jojo.intention.salary.invalid".localized])
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("tracker.intention.salary.editor")
                            if showsSalary {
                                salaryPicker
                                salaryInput("jojo.intention.salary.min".localized, text: $minimumSalaryText, identifier: "tracker.intention.salary.min")
                                salaryInput("jojo.intention.salary.max".localized, text: $maximumSalaryText, identifier: "tracker.intention.salary.max")
                                if !validSalary {
                                    Text("jojo.intention.salary.invalid".localized).font(.footnote).foregroundStyle(.red)
                                }
                            }
                        }
                    }
                    intentionRow(divider: false) {
                        Menu {
                            Button("jojo.intention.optional".localized) { draft.searchAvailability = nil }
                            ForEach(JobSearchAvailability.allCases) { item in
                                Button { draft.searchAvailability = item } label: {
                                    if draft.searchAvailability == item { Label(item.title, systemImage: "checkmark") }
                                    else { Text(item.title) }
                                }
                            }
                        } label: {
                            selectionLabel("tracker.design.intention.availability".localized,
                                           values: [draft.searchAvailability?.title ?? "jojo.intention.optional".localized])
                        }
                        .accessibilityIdentifier("tracker.intention.availability")
                    }
                }
                .modifier(TrackerPaper())

                TrackerFormAction(title: "tracker.design.intention.save".localized, action: save)
                    .disabled(loadingAvatar || (hasIntentionChanges && (!draft.isValid || !validSalary))
                              || (!draft.isValid && avatarDraft == originalAvatar))
                    .accessibilityIdentifier("tracker.intention.save")
                Button {
                    showsAdvanced.toggle()
                } label: {
                    HStack {
                        Text("tracker.design.intention.more".localized)
                        Spacer()
                        Image(systemName: showsAdvanced ? "chevron.up" : "chevron.down")
                    }
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(TrackerLayout.blue)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("tracker.intention.advanced")
                if showsAdvanced {
                VStack(spacing: 0) {
                    intentionRow {
                        NavigationLink {
                            IntentionOptionsView(title: "job.intention.industry".localized, options: JobIntentionPresets.industries,
                                                 selection: $draft.industries, maximum: JobIntentionPresets.maxIndustries)
                        } label: { selectionLabel("job.intention.industry".localized, values: draft.industries) }
                        .accessibilityIdentifier("tracker.intention.industries")
                    }
                    intentionRow {
                        Picker("job.intention.type".localized, selection: $draft.jobType) {
                            ForEach(JobType.allCases, id: \.self) { Text($0.displayName).tag($0) }
                        }
                    }
                    intentionRow {
                        Picker("job.intention.experience".localized, selection: $draft.experience) {
                            ForEach(WorkExperience.allCases, id: \.self) { Text($0.displayName).tag($0) }
                        }
                    }
                    intentionRow(divider: false) {
                        Picker("job.intention.education".localized, selection: $draft.education) {
                            ForEach(EducationLevel.allCases, id: \.self) { Text($0.displayName).tag($0) }
                        }
                    }
                }
                .modifier(TrackerPaper())
                }
            }
            .padding(.horizontal, TrackerLayout.inset).padding(.vertical, 8)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(TrackerLayout.canvas.ignoresSafeArea())
        .interactiveDismissDisabled(hasChanges)
        .safeAreaInset(edge: .top, spacing: 0) {
            TrackerChildHeader(title: "tracker.design.intention.title".localized,
                               backIdentifier: "tracker.intention.cancel", back: {
                if hasChanges { showingDiscard = true } else { dismiss() }
            }) {}
            .padding(.horizontal, TrackerLayout.inset)
            .background(TrackerLayout.canvas)
        }
        .toolbar(.hidden, for: .navigationBar)
        .confirmationDialog("jojo.profile.discard".localized, isPresented: $showingDiscard) {
            Button("jojo.profile.discard.confirm".localized, role: .destructive) { dismiss() }
            Button("common.cancel".localized, role: .cancel) { }
        }
    }

    private func save() {
        if hasIntentionChanges {
            guard draft.isValid, validSalary, let salaryRange else { return }
            draft.salaryRange = salaryRange
            draft.position = draft.position.trimmingCharacters(in: .whitespacesAndNewlines)
            draft.updatedAt = Date()
            profileManager.setJobIntention(draft, syncToServer: false)
        }
        if avatarDraft != originalAvatar { profileManager.setLocalAvatar(avatarDraft) }
        dismiss()
    }

    private var salaryPicker: some View {
        Picker("jojo.intention.salary.presets".localized, selection: Binding(
            get: { salaryRange.flatMap { SalaryRange.presets.firstIndex(of: $0) } ?? -1 },
            set: { index in
                guard SalaryRange.presets.indices.contains(index) else { return }
                let range = SalaryRange.presets[index]
                minimumSalaryText = String(range.min)
                maximumSalaryText = String(range.max)
            }
        )) {
            if salaryRange.map({ !SalaryRange.presets.contains($0) }) ?? true {
                Text(salaryRange?.displayText ?? "jojo.intention.salary.invalid".localized).tag(-1)
            }
            ForEach(Array(SalaryRange.presets.enumerated()), id: \.offset) { index, range in
                Text(range.displayText).tag(index)
            }
        }
    }

    private func intentionRow<Content: View>(divider: Bool = true, @ViewBuilder content: () -> Content) -> some View {
        content()
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .padding(.horizontal, 12).padding(.vertical, 7)
            .overlay(alignment: .bottom) {
                if divider { TrackerLayout.divider.frame(height: 1).allowsHitTesting(false) }
            }
    }

    private func salaryInput(_ title: String, text: Binding<String>, identifier: String) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            Text(title)
            TextField("0", text: text)
                .keyboardType(.numberPad)
                .multilineTextAlignment(dynamicTypeSize.isAccessibilitySize ? .leading : .trailing)
                .accessibilityIdentifier(identifier)
        }
    }

    private func selectionLabel(_ title: String, values: [String]) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(.footnote.weight(.semibold)).foregroundStyle(TrackerLayout.label)
                Text(values.isEmpty ? "jojo.intention.optional".localized : values.joined(separator: "、"))
                    .font(.subheadline.weight(.semibold)).foregroundStyle(TrackerLayout.ink)
            }
            Spacer(minLength: 8)
            TrackerChevron()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

private struct IntentionOptionsView: View {
    let title: String
    let options: [String]
    @Binding var selection: [String]
    let maximum: Int
    @State private var search = ""
    @State private var custom = ""

    private var allOptions: [String] {
        options + selection.filter { !options.contains($0) }
    }
    private var customValue: String { custom.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        List {
            Section {
                Text(String(format: "jojo.intention.selection.limit".localized, selection.count, maximum))
                    .font(.subheadline).foregroundStyle(Color.secondaryText)
                ForEach(allOptions.filter { search.isEmpty || $0.localizedCaseInsensitiveContains(search) }, id: \.self) { option in
                    Button {
                        if selection.contains(option) { selection.removeAll { $0 == option } }
                        else if selection.count < maximum { selection.append(option) }
                    } label: {
                        HStack {
                            Text(option).foregroundStyle(Color.primaryText)
                            Spacer()
                            if selection.contains(option) { Image(systemName: "checkmark").foregroundStyle(Color.primaryAccent) }
                        }
                    }
                    .disabled(!selection.contains(option) && selection.count >= maximum)
                    .accessibilityAddTraits(selection.contains(option) ? .isSelected : [])
                }
            }
            Section("jojo.intention.custom".localized) {
                TextField("jojo.intention.custom.placeholder".localized, text: $custom)
                    .accessibilityIdentifier("tracker.intention.custom")
                Button("common.add".localized) {
                    selection.append(customValue)
                    custom = ""
                }
                .disabled(customValue.isEmpty || selection.contains(customValue) || selection.count >= maximum)
                .accessibilityIdentifier("tracker.intention.custom.add")
            }
        }
        .searchable(text: $search)
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Color.background)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
    }
}
