import SwiftUI

struct PublicPreferenceSettingsView: View {
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss

    @State private var targetRegionsText: String = ""
    @State private var education: String = ""
    @State private var major: String = ""
    @State private var hukou: String = ""
    @State private var graduateStatus: String = ""
    @State private var selectedCategories: Set<PublicOpportunityCategory> = []

    var body: some View {
        Form {
            Section("基础偏好") {
                TextField("意向地区，逗号分隔", text: $targetRegionsText)
                TextField("学历", text: $education)
                TextField("专业", text: $major)
                TextField("户籍要求", text: $hukou)
                TextField("应届/往届", text: $graduateStatus)
            }

            Section("机会类型") {
                ForEach(PublicOpportunityCategory.allCases) { category in
                    Button(action: {
                        if selectedCategories.contains(category) {
                            selectedCategories.remove(category)
                        } else {
                            selectedCategories.insert(category)
                        }
                    }) {
                        HStack {
                            Text(category.displayName)
                            Spacer()
                            if selectedCategories.contains(category) {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundColor(category.tintColor)
                            }
                        }
                    }
                }
            }

            Section {
                Button("保存偏好") {
                    savePreference()
                }
            }
        }
        .navigationTitle("考公偏好")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            loadPreference()
        }
    }

    private func loadPreference() {
        let preference = dataManager.publicProfilePreference
        targetRegionsText = preference.targetRegions.joined(separator: "，")
        education = preference.education
        major = preference.major
        hukou = preference.hukou
        graduateStatus = preference.graduateStatus
        selectedCategories = Set(preference.preferredCategories)
    }

    private func savePreference() {
        let regions = targetRegionsText
            .split(separator: "，")
            .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        let preference = PublicProfilePreference(
            targetRegions: regions,
            education: education,
            major: major,
            hukou: hukou,
            graduateStatus: graduateStatus,
            preferredCategories: Array(selectedCategories)
        )
        dataManager.updatePublicProfilePreference(preference)
        dismiss()
    }
}
