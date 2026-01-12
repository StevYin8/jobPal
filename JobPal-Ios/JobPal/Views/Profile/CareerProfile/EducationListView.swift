import SwiftUI

struct EducationListView: View {
    @StateObject private var service = CareerProfileService.shared
    @State private var showAddSheet = false
    @State private var editingEducation: Education?
    
    var body: some View {
        ZStack {
            Color.background
                .ignoresSafeArea()
            
            if service.profile.educations.isEmpty {
                // 空状态
                VStack(spacing: 16) {
                    Text("🎓")
                        .font(.system(size: 60))
                    
                    Text("career.education.empty_title".localized)
                        .font(.system(size: 18))
                        .foregroundColor(Color.secondaryText)
                    
                    Text("career.education.empty_subtitle".localized)
                        .font(.system(size: 14))
                        .foregroundColor(Color.tertiaryText)
                    
                    Button(action: {
                        editingEducation = nil
                        showAddSheet = true
                    }) {
                        Text("career.education.add".localized)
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
                            ForEach(service.profile.educations) { edu in
                                EducationCard(
                                    education: edu,
                                    onEdit: {
                                        editingEducation = edu
                                        showAddSheet = true
                                    },
                                    onDelete: {
                                        service.deleteEducation(id: edu.id)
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
                        editingEducation = nil
                        showAddSheet = true
                    }) {
                        Text("career.education.add".localized)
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
        .navigationTitle("career.education.title".localized)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showAddSheet) {
            EducationEditSheet(
                education: editingEducation,
                onSave: { edu in
                    if editingEducation != nil {
                        service.updateEducation(edu)
                    } else {
                        service.addEducation(edu)
                    }
                    showAddSheet = false
                }
            )
        }
    }
}

// MARK: - 教育经历卡片
struct EducationCard: View {
    let education: Education
    let onEdit: () -> Void
    let onDelete: () -> Void
    
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(education.school)
                        .font(.system(size: 17, weight: .medium))
                        .foregroundColor(Color.primaryText)
                    
                    HStack(spacing: 4) {
                        if !education.major.isEmpty {
                            Text(education.major)
                                .font(.system(size: 14))
                                .foregroundColor(Color.secondaryText)
                        }
                        if !education.degree.isEmpty {
                            Text("· \(education.degreeText)")
                                .font(.system(size: 14))
                                .foregroundColor(Color.secondaryText)
                        }
                    }
                    
                    Text(education.dateRangeText)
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
        }
        .padding(16)
        .background(Color.secondaryBackground)
        .cornerRadius(12)
    }
}

// MARK: - 教育经历编辑
struct EducationEditSheet: View {
    @Environment(\.presentationMode) var presentationMode
    let education: Education?
    let onSave: (Education) -> Void
    
    @State private var school: String = ""
    @State private var major: String = ""
    @State private var degree: String = ""
    @State private var startDate: String = ""
    @State private var endDate: String = ""
    @State private var isCurrent: Bool = false
    @State private var description: String = ""
    
    @State private var showStartDatePicker = false
    @State private var showEndDatePicker = false
    @State private var tempYear: Int = Calendar.current.component(.year, from: Date())
    @State private var tempMonth: Int = Calendar.current.component(.month, from: Date())
    
    private var isEditing: Bool { education != nil }
    
    var body: some View {
        NavigationView {
            ZStack {
                Color.background
                    .ignoresSafeArea()
                
                VStack(spacing: 0) {
                    ScrollView {
                        VStack(spacing: 16) {
                            // 学校名称
                            FormTextField(
                                label: "career.education.school".localized,
                                placeholder: "career.education.school_placeholder".localized,
                                text: $school
                            )
                            
                            // 专业
                            FormTextField(
                                label: "career.education.major".localized,
                                placeholder: "career.education.major_placeholder".localized,
                                text: $major
                            )
                            
                            // 学历
                            VStack(alignment: .leading, spacing: 8) {
                                Text("career.education.degree".localized)
                                    .font(.system(size: 14))
                                    .foregroundColor(Color.secondaryText)
                                
                                FlowLayout(spacing: CGFloat(8)) {
                                    ForEach(degreeOptions, id: \.value) { option in
                                        Button(action: {
                                            degree = option.value
                                        }) {
                                            Text(option.label)
                                                .font(.system(size: 14))
                                                .foregroundColor(degree == option.value ? .white : Color.primaryText)
                                                .padding(.horizontal, 16)
                                                .padding(.vertical, 8)
                                                .background(degree == option.value ? Color.primaryAccent : Color.tertiaryBackground)
                                                .cornerRadius(18)
                                        }
                                    }
                                }
                            }
                            .padding(16)
                            .background(Color.secondaryBackground)
                            .cornerRadius(12)
                            
                            // 时间
                            HStack(spacing: 16) {
                                // 开始时间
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
                                
                                // 结束时间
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
                            
                            // 在读
                            HStack {
                                Toggle(isOn: $isCurrent) {
                                    Text("career.education.is_current".localized)
                                        .font(.system(size: 14))
                                        .foregroundColor(Color.primaryText)
                                }
                                .toggleStyle(CheckboxToggleStyle())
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
                            .background(school.trimmingCharacters(in: .whitespaces).isEmpty ? Color.gray : Color.primaryAccent)
                            .cornerRadius(25)
                    }
                    .disabled(school.trimmingCharacters(in: .whitespaces).isEmpty)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 34)
                }
            }
            .navigationTitle(isEditing ? "career.education.edit".localized : "career.education.add".localized)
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
            if let edu = education {
                school = edu.school
                major = edu.major
                degree = edu.degree
                startDate = edu.startDate
                endDate = edu.endDate
                isCurrent = edu.isCurrent
                description = edu.description
            }
        }
    }
    
    private var degreeOptions: [(value: String, label: String)] {
        [
            ("high_school", "career.degree.high_school".localized),
            ("associate", "career.degree.associate".localized),
            ("bachelor", "career.degree.bachelor".localized),
            ("master", "career.degree.master".localized),
            ("phd", "career.degree.phd".localized)
        ]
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
    
    private func save() {
        var edu = education ?? Education()
        edu.school = school
        edu.major = major
        edu.degree = degree
        edu.startDate = startDate
        edu.endDate = endDate
        edu.isCurrent = isCurrent
        edu.description = description
        onSave(edu)
    }
}

// MARK: - 通用组件
struct FormTextField: View {
    let label: String
    let placeholder: String
    @Binding var text: String
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(label)
                .font(.system(size: 14))
                .foregroundColor(Color.secondaryText)
            
            TextField(placeholder, text: $text)
                .font(.system(size: 15))
                .padding(12)
                .background(Color.tertiaryBackground)
                .cornerRadius(10)
        }
        .padding(16)
        .background(Color.secondaryBackground)
        .cornerRadius(12)
    }
}

struct CheckboxToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack {
            Image(systemName: configuration.isOn ? "checkmark.square.fill" : "square")
                .foregroundColor(configuration.isOn ? Color.primaryAccent : Color.gray)
                .font(.system(size: 20))
                .onTapGesture {
                    configuration.isOn.toggle()
                }
            
            configuration.label
        }
    }
}

// MARK: - 日期选择器
struct DatePickerSheet: View {
    let title: String
    @Binding var year: Int
    @Binding var month: Int
    let onConfirm: () -> Void
    let onCancel: () -> Void
    
    private let years: [Int] = Array((1970...(Calendar.current.component(.year, from: Date()) + 5)).reversed())
    private let months: [Int] = Array(1...12)
    
    var body: some View {
        VStack(spacing: 0) {
            // 标题栏
            HStack {
                Button(action: onCancel) {
                    Text("common.cancel".localized)
                        .foregroundColor(Color.secondaryText)
                }
                
                Spacer()
                
                Text(title)
                    .font(.system(size: 17, weight: .medium))
                    .foregroundColor(Color.primaryText)
                
                Spacer()
                
                Button(action: onConfirm) {
                    Text("common.confirm".localized)
                        .foregroundColor(Color.primaryAccent)
                        .fontWeight(.medium)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
            .background(Color.secondaryBackground)
            
            Divider()
            
            // 选择器
            HStack(spacing: 0) {
                // 年份
                Picker("Year", selection: $year) {
                    ForEach(years, id: \.self) { y in
                        Text("\(y)").tag(y)
                    }
                }
                .pickerStyle(.wheel)
                .frame(maxWidth: .infinity)
                
                // 月份
                Picker("Month", selection: $month) {
                    ForEach(months, id: \.self) { m in
                        Text("\(m)" + "career.date.month".localized).tag(m)
                    }
                }
                .pickerStyle(.wheel)
                .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 20)
        }
        .background(Color.secondaryBackground)
    }
}
