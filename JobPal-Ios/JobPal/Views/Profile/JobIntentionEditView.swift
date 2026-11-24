import SwiftUI

/// 求职意向在本机编辑；选择器只修改草稿，确认保存后才写入个人资料。
struct JobIntentionEditView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ObservedObject private var profileManager = UserProfileManager.shared
    @State private var draft: JobIntention
    private let original: JobIntention
    @State private var showingDiscard = false

    init() {
        let intention = UserProfileManager.shared.jobIntention ?? .empty()
        original = intention
        _draft = State(initialValue: intention)
    }

    private var hasChanges: Bool { draft != original }
    private var validSalary: Bool {
        draft.salaryRange.min >= 0 && draft.salaryRange.max >= draft.salaryRange.min
    }

    var body: some View {
        Form {
            Section {
                HStack(spacing: 12) {
                    JoJoIllustration(pose: .thinking, size: 64)
                    Text("jojo.intention.intro".localized).font(.subheadline).foregroundStyle(Color.secondaryText)
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text("job.intention.position".localized).font(.subheadline)
                    TextField("job.intention.position.placeholder".localized, text: $draft.position,
                              prompt: Text("job.intention.position.placeholder".localized).foregroundColor(.secondaryText),
                              axis: .vertical)
                        .accessibilityIdentifier("tracker.intention.position")
                }
                Picker("job.intention.type".localized, selection: $draft.jobType) {
                    ForEach(JobType.allCases, id: \.self) { Text($0.displayName).tag($0) }
                }
                Picker("job.intention.experience".localized, selection: $draft.experience) {
                    ForEach(WorkExperience.allCases, id: \.self) { Text($0.displayName).tag($0) }
                }
                Picker("job.intention.education".localized, selection: $draft.education) {
                    ForEach(EducationLevel.allCases, id: \.self) { Text($0.displayName).tag($0) }
                }
            } footer: {
                if !draft.isValid { Text("jojo.intention.required".localized) }
            }
            Section {
                NavigationLink {
                    IntentionOptionsView(title: "job.intention.cities".localized, options: JobIntentionPresets.cities,
                                         selection: $draft.workCities, maximum: JobIntentionPresets.maxCities)
                } label: {
                    selectionLabel("job.intention.cities".localized, values: draft.workCities)
                }
                .accessibilityIdentifier("tracker.intention.cities")
                NavigationLink {
                    IntentionOptionsView(title: "job.intention.industry".localized, options: JobIntentionPresets.industries,
                                         selection: $draft.industries, maximum: JobIntentionPresets.maxIndustries)
                } label: {
                    selectionLabel("job.intention.industry".localized, values: draft.industries)
                }
                .accessibilityIdentifier("tracker.intention.industries")
            }
            Section {
                Picker("jojo.intention.salary.presets".localized, selection: Binding(
                    get: { SalaryRange.presets.firstIndex(of: draft.salaryRange) ?? -1 },
                    set: { if SalaryRange.presets.indices.contains($0) { draft.salaryRange = SalaryRange.presets[$0] } }
                )) {
                    if !SalaryRange.presets.contains(draft.salaryRange) { Text(draft.salaryRange.displayText).tag(-1) }
                    ForEach(Array(SalaryRange.presets.enumerated()), id: \.offset) { index, range in
                        Text(range.displayText).tag(index)
                    }
                }
                salaryInput("jojo.intention.salary.min".localized, value: $draft.salaryRange.min, identifier: "tracker.intention.salary.min")
                salaryInput("jojo.intention.salary.max".localized, value: $draft.salaryRange.max, identifier: "tracker.intention.salary.max")
            } header: { Text("job.intention.salary".localized) } footer: {
                Text((validSalary ? "jojo.intention.salary.help" : "jojo.intention.salary.invalid").localized)
                    .foregroundStyle(validSalary ? Color.secondaryText : Color.red)
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.background)
        .navigationTitle("job.intention.card.title".localized)
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true)
        .interactiveDismissDisabled(hasChanges)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("common.cancel".localized) {
                    if hasChanges { showingDiscard = true } else { dismiss() }
                }
                .accessibilityIdentifier("tracker.intention.cancel")
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("profile.save.button".localized) {
                    draft.position = draft.position.trimmingCharacters(in: .whitespacesAndNewlines)
                    draft.updatedAt = Date()
                    profileManager.setJobIntention(draft, syncToServer: false)
                    dismiss()
                }
                .disabled(!draft.isValid || !validSalary)
                .accessibilityIdentifier("tracker.intention.save")
            }
        }
        .confirmationDialog("jojo.profile.discard".localized, isPresented: $showingDiscard) {
            Button("jojo.profile.discard.confirm".localized, role: .destructive) { dismiss() }
            Button("common.cancel".localized, role: .cancel) { }
        }
    }

    private func salaryInput(_ title: String, value: Binding<Int>, identifier: String) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            Text(title)
            TextField("0", value: value, format: .number)
                .keyboardType(.numberPad)
                .multilineTextAlignment(dynamicTypeSize.isAccessibilitySize ? .leading : .trailing)
                .accessibilityIdentifier(identifier)
        }
    }

    private func selectionLabel(_ title: String, values: [String]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).foregroundStyle(Color.primaryText)
            Text(values.isEmpty ? "jojo.intention.optional".localized : values.joined(separator: "、"))
                .font(.subheadline).foregroundStyle(Color.secondaryText)
        }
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
    }
}
