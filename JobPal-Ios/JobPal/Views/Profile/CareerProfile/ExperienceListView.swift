import SwiftUI

struct ExperienceListView: View {
    @StateObject private var service = CareerProfileService.shared
    @State private var showAddSheet = false
    @State private var editingExperience: Experience?
    
    var body: some View {
        ZStack {
            Color.background
                .ignoresSafeArea()
            
            if service.profile.experiences.isEmpty {
                // 空状态
                VStack(spacing: 16) {
                    Text("💼")
                        .font(.system(size: 60))
                    
                    Text("career.experience.empty_title".localized)
                        .font(.system(size: 18))
                        .foregroundColor(Color.secondaryText)
                    
                    Text("career.experience.empty_subtitle".localized)
                        .font(.system(size: 14))
                        .foregroundColor(Color.tertiaryText)
                    
                    Button(action: {
                        editingExperience = nil
                        showAddSheet = true
                    }) {
                        Text("career.experience.add".localized)
                            .font(.system(size: 15))
                            .foregroundColor(.white)
                            .padding(.horizontal, 24)
                            .padding(.vertical, 12)
                            .background(Color.primaryAccent)
                            .cornerRadius(22)
                    }
                    .padding(.top, 8)
                }
            } else {
                VStack(spacing: 0) {
                    ScrollView {
                        LazyVStack(spacing: 12) {
                            ForEach(service.profile.experiences) { exp in
                                ExperienceCard(
                                    experience: exp,
                                    onEdit: {
                                        editingExperience = exp
                                        showAddSheet = true
                                    },
                                    onDelete: {
                                        service.deleteExperience(id: exp.id)
                                    }
                                )
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 16)
                        .padding(.bottom, 100)
                    }
                    
                    // 添加按钮
                    Button(action: {
                        editingExperience = nil
                        showAddSheet = true
                    }) {
                        Text("career.experience.add".localized)
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 50)
                            .background(Color.primaryAccent)
                            .cornerRadius(25)
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 40)
                }
            }
        }
        .navigationTitle("career.experience.title".localized)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showAddSheet) {
            ExperienceEditSheet(
                experience: editingExperience,
                onSave: { exp in
                    if editingExperience != nil {
                        service.updateExperience(exp)
                    } else {
                        service.addExperience(exp)
                    }
                    showAddSheet = false
                }
            )
        }
    }
}

// MARK: - 工作经历卡片
struct ExperienceCard: View {
    let experience: Experience
    let onEdit: () -> Void
    let onDelete: () -> Void
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(experience.company)
                        .font(.system(size: 17, weight: .medium))
                        .foregroundColor(Color.primaryText)
                    
                    Text(experience.position)
                        .font(.system(size: 15))
                        .foregroundColor(Color.secondaryText)
                    
                    Text(experience.dateRangeText)
                        .font(.system(size: 13))
                        .foregroundColor(Color.tertiaryText)
                        .padding(.top, 2)
                }
                
                Spacer()
                
                HStack(spacing: 12) {
                    Button(action: onEdit) {
                        Image(systemName: "square.and.pencil")
                            .font(.system(size: 18))
                            .foregroundColor(Color.primaryAccent)
                    }
                    
                    Button(action: onDelete) {
                        Image(systemName: "trash")
                            .font(.system(size: 18))
                            .foregroundColor(Color.red)
                    }
                }
            }
            
            if !experience.description.isEmpty {
                Text(experience.description)
                    .font(.system(size: 14))
                    .foregroundColor(Color.secondaryText)
                    .lineLimit(3)
            }
            
            if !experience.achievements.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(experience.achievements, id: \.self) { achievement in
                        HStack(alignment: .top, spacing: 8) {
                            Text("•")
                                .font(.system(size: 14))
                                .foregroundColor(Color.primaryAccent)
                            
                            Text(achievement)
                                .font(.system(size: 14))
                                .foregroundColor(Color.primaryText)
                        }
                    }
                }
            }
        }
        .padding(16)
        .background(Color.secondaryBackground)
        .cornerRadius(12)
    }
}

// MARK: - 工作经历编辑
struct ExperienceEditSheet: View {
    @Environment(\.presentationMode) var presentationMode
    let experience: Experience?
    let onSave: (Experience) -> Void
    
    @State private var company: String = ""
    @State private var position: String = ""
    @State private var startDate: String = ""
    @State private var endDate: String = ""
    @State private var isCurrent: Bool = false
    @State private var description: String = ""
    @State private var achievements: [String] = []
    @State private var achievementInput: String = ""
    
    @State private var showStartDatePicker = false
    @State private var showEndDatePicker = false
    @State private var tempYear: Int = Calendar.current.component(.year, from: Date())
    @State private var tempMonth: Int = Calendar.current.component(.month, from: Date())
    
    private var isEditing: Bool { experience != nil }
    
    var body: some View {
        NavigationView {
            ZStack {
                Color.background
                    .ignoresSafeArea()
                
                VStack(spacing: 0) {
                    ScrollView {
                        VStack(spacing: 16) {
                            // 公司名称
                            FormTextField(
                                label: "career.experience.company".localized,
                                placeholder: "career.experience.company_placeholder".localized,
                                text: $company
                            )
                            
                            // 职位
                            FormTextField(
                                label: "career.experience.position".localized,
                                placeholder: "career.experience.position_placeholder".localized,
                                text: $position
                            )
                            
                            // 时间
                            HStack(spacing: 16) {
                                VStack(alignment: .leading, spacing: 8) {
                                    Text("career.date.start".localized)
                                        .font(.system(size: 14))
                                        .foregroundColor(Color.secondaryText)
                                    
                                    Button(action: {
                                        parseDate(startDate)
                                        showStartDatePicker = true
                                    }) {
                                        HStack {
                                            Text(startDate.isEmpty ? "career.date.select".localized : formatDateDisplay(startDate))
                                                .font(.system(size: 15))
                                                .foregroundColor(startDate.isEmpty ? Color.tertiaryText : Color.primaryText)
                                            
                                            Spacer()
                                            
                                            Image(systemName: "calendar")
                                                .foregroundColor(Color.tertiaryText)
                                        }
                                        .padding(12)
                                        .background(Color.tertiaryBackground)
                                        .cornerRadius(10)
                                    }
                                }
                                
                                VStack(alignment: .leading, spacing: 8) {
                                    Text("career.date.end".localized)
                                        .font(.system(size: 14))
                                        .foregroundColor(Color.secondaryText)
                                    
                                    Button(action: {
                                        if !isCurrent {
                                            parseDate(endDate)
                                            showEndDatePicker = true
                                        }
                                    }) {
                                        HStack {
                                            Text(isCurrent ? "career.date.present".localized : (endDate.isEmpty ? "career.date.select".localized : formatDateDisplay(endDate)))
                                                .font(.system(size: 15))
                                                .foregroundColor(isCurrent || !endDate.isEmpty ? Color.primaryText : Color.tertiaryText)
                                            
                                            Spacer()
                                            
                                            Image(systemName: "calendar")
                                                .foregroundColor(Color.tertiaryText)
                                        }
                                        .padding(12)
                                        .background(isCurrent ? Color.gray.opacity(0.1) : Color.tertiaryBackground)
                                        .cornerRadius(10)
                                    }
                                    .disabled(isCurrent)
                                }
                            }
                            .padding(16)
                            .background(Color.secondaryBackground)
                            .cornerRadius(12)
                            
                            // 在职
                            HStack {
                                Toggle(isOn: $isCurrent) {
                                    Text("career.experience.is_current".localized)
                                        .font(.system(size: 14))
                                        .foregroundColor(Color.primaryText)
                                }
                                .toggleStyle(CheckboxToggleStyle())
                            }
                            .padding(16)
                            .background(Color.secondaryBackground)
                            .cornerRadius(12)
                            
                            // 工作描述
                            VStack(alignment: .leading, spacing: 8) {
                                Text("career.experience.description".localized)
                                    .font(.system(size: 14))
                                    .foregroundColor(Color.secondaryText)
                                
                                TextEditor(text: $description)
                                    .font(.system(size: 15))
                                    .frame(height: 80)
                                    .padding(8)
                                    .background(Color.tertiaryBackground)
                                    .cornerRadius(10)
                                    .scrollContentBackground(.hidden)
                            }
                            .padding(16)
                            .background(Color.secondaryBackground)
                            .cornerRadius(12)
                            
                            // 主要成就
                            VStack(alignment: .leading, spacing: 8) {
                                Text("career.experience.achievements".localized)
                                    .font(.system(size: 14))
                                    .foregroundColor(Color.secondaryText)
                                
                                HStack(spacing: 10) {
                                    TextField("career.experience.achievement_placeholder".localized, text: $achievementInput)
                                        .font(.system(size: 15))
                                        .padding(12)
                                        .background(Color.tertiaryBackground)
                                        .cornerRadius(10)
                                    
                                    Button(action: addAchievement) {
                                        Text("common.add".localized)
                                            .font(.system(size: 15))
                                            .foregroundColor(.white)
                                            .padding(.horizontal, 16)
                                            .frame(height: 44)
                                            .background(achievementInput.trimmingCharacters(in: .whitespaces).isEmpty ? Color.gray : Color.primaryAccent)
                                            .cornerRadius(10)
                                    }
                                    .disabled(achievementInput.trimmingCharacters(in: .whitespaces).isEmpty)
                                }
                                
                                if !achievements.isEmpty {
                                    VStack(alignment: .leading, spacing: 8) {
                                        ForEach(Array(achievements.enumerated()), id: \.offset) { index, item in
                                            HStack {
                                                Text("• \(item)")
                                                    .font(.system(size: 14))
                                                    .foregroundColor(Color.primaryText)
                                                
                                                Spacer()
                                                
                                                Button(action: {
                                                    achievements.remove(at: index)
                                                }) {
                                                    Image(systemName: "xmark")
                                                        .font(.system(size: 12))
                                                        .foregroundColor(Color.tertiaryText)
                                                }
                                            }
                                            .padding(.vertical, 8)
                                        }
                                    }
                                    .padding(.top, 8)
                                }
                            }
                            .padding(16)
                            .background(Color.secondaryBackground)
                            .cornerRadius(12)
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 16)
                        .padding(.bottom, 100)
                    }
                    
                    // 保存按钮
                    Button(action: save) {
                        Text("common.save".localized)
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 50)
                            .background(company.trimmingCharacters(in: .whitespaces).isEmpty ? Color.gray : Color.primaryAccent)
                            .cornerRadius(25)
                    }
                    .disabled(company.trimmingCharacters(in: .whitespaces).isEmpty)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 34)
                }
            }
            .navigationTitle(isEditing ? "career.experience.edit".localized : "career.experience.add".localized)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(content: {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(action: {
                        presentationMode.wrappedValue.dismiss()
                    }) {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(Color.gray)
                    }
                }
            })
            .sheet(isPresented: $showStartDatePicker) {
                DatePickerSheet(
                    title: "career.date.select_start".localized,
                    year: $tempYear,
                    month: $tempMonth,
                    onConfirm: {
                        startDate = String(format: "%04d-%02d", tempYear, tempMonth)
                        showStartDatePicker = false
                    },
                    onCancel: {
                        showStartDatePicker = false
                    }
                )
                .presentationDetents([.height(350)])
            }
            .sheet(isPresented: $showEndDatePicker) {
                DatePickerSheet(
                    title: "career.date.select_end".localized,
                    year: $tempYear,
                    month: $tempMonth,
                    onConfirm: {
                        endDate = String(format: "%04d-%02d", tempYear, tempMonth)
                        showEndDatePicker = false
                    },
                    onCancel: {
                        showEndDatePicker = false
                    }
                )
                .presentationDetents([.height(350)])
            }
        }
        .onAppear {
            if let exp = experience {
                company = exp.company
                position = exp.position
                startDate = exp.startDate
                endDate = exp.endDate
                isCurrent = exp.isCurrent
                description = exp.description
                achievements = exp.achievements
            }
        }
    }
    
    private func parseDate(_ dateStr: String) {
        if !dateStr.isEmpty {
            let parts = dateStr.split(separator: "-")
            if parts.count >= 2 {
                tempYear = Int(parts[0]) ?? Calendar.current.component(.year, from: Date())
                tempMonth = Int(parts[1]) ?? Calendar.current.component(.month, from: Date())
            }
        } else {
            tempYear = Calendar.current.component(.year, from: Date())
            tempMonth = Calendar.current.component(.month, from: Date())
        }
    }
    
    private func formatDateDisplay(_ dateStr: String) -> String {
        let parts = dateStr.split(separator: "-")
        if parts.count >= 2 {
            return "\(parts[0]).\(parts[1])"
        }
        return dateStr
    }
    
    private func addAchievement() {
        let text = achievementInput.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return }
        achievements.append(text)
        achievementInput = ""
    }
    
    private func save() {
        var exp = experience ?? Experience()
        exp.company = company
        exp.position = position
        exp.startDate = startDate
        exp.endDate = endDate
        exp.isCurrent = isCurrent
        exp.description = description
        exp.achievements = achievements
        onSave(exp)
    }
}
