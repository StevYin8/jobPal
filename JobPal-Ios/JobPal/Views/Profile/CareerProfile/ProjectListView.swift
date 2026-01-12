import SwiftUI

struct ProjectListView: View {
    @StateObject private var service = CareerProfileService.shared
    @State private var showAddSheet = false
    @State private var editingProject: Project?
    
    var body: some View {
        ZStack {
            Color.background
                .ignoresSafeArea()
            
            if service.profile.projects.isEmpty {
                // 空状态
                VStack(spacing: 16) {
                    Text("🚀")
                        .font(.system(size: 60))
                    
                    Text("career.project.empty_title".localized)
                        .font(.system(size: 18))
                        .foregroundColor(Color.secondaryText)
                    
                    Text("career.project.empty_subtitle".localized)
                        .font(.system(size: 14))
                        .foregroundColor(Color.tertiaryText)
                    
                    Button(action: {
                        editingProject = nil
                        showAddSheet = true
                    }) {
                        Text("career.project.add".localized)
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
                            ForEach(service.profile.projects) { proj in
                                ProjectCard(
                                    project: proj,
                                    onEdit: {
                                        editingProject = proj
                                        showAddSheet = true
                                    },
                                    onDelete: {
                                        service.deleteProject(id: proj.id)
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
                        editingProject = nil
                        showAddSheet = true
                    }) {
                        Text("career.project.add".localized)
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
        .navigationTitle("career.project.title".localized)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showAddSheet) {
            ProjectEditSheet(
                project: editingProject,
                onSave: { proj in
                    if editingProject != nil {
                        service.updateProject(proj)
                    } else {
                        service.addProject(proj)
                    }
                    showAddSheet = false
                }
            )
        }
    }
}

// MARK: - 项目经历卡片
struct ProjectCard: View {
    let project: Project
    let onEdit: () -> Void
    let onDelete: () -> Void
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(project.name)
                        .font(.system(size: 17, weight: .medium))
                        .foregroundColor(Color.primaryText)
                    
                    if !project.role.isEmpty {
                        Text(project.role)
                            .font(.system(size: 15))
                            .foregroundColor(Color.secondaryText)
                    }
                    
                    Text(project.dateRangeText)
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
            
            if !project.description.isEmpty {
                Text(project.description)
                    .font(.system(size: 14))
                    .foregroundColor(Color.secondaryText)
                    .lineLimit(3)
            }
            
            if !project.techStack.isEmpty {
                FlowLayout(spacing: CGFloat(6)) {
                    ForEach(project.techStack, id: \.self) { tech in
                        Text(tech)
                            .font(.system(size: 12))
                            .foregroundColor(Color.primaryAccent)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(Color.primaryAccent.opacity(0.1))
                            .cornerRadius(12)
                    }
                }
            }
            
            if !project.highlights.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(project.highlights, id: \.self) { highlight in
                        HStack(alignment: .top, spacing: 8) {
                            Text("•")
                                .font(.system(size: 14))
                                .foregroundColor(Color.primaryAccent)
                            
                            Text(highlight)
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

// MARK: - 项目经历编辑
struct ProjectEditSheet: View {
    @Environment(\.presentationMode) var presentationMode
    let project: Project?
    let onSave: (Project) -> Void
    
    @State private var name: String = ""
    @State private var role: String = ""
    @State private var startDate: String = ""
    @State private var endDate: String = ""
    @State private var description: String = ""
    @State private var highlights: [String] = []
    @State private var techStack: [String] = []
    @State private var link: String = ""
    
    @State private var highlightInput: String = ""
    @State private var techInput: String = ""
    
    @State private var showStartDatePicker = false
    @State private var showEndDatePicker = false
    @State private var tempYear: Int = Calendar.current.component(.year, from: Date())
    @State private var tempMonth: Int = Calendar.current.component(.month, from: Date())
    
    private var isEditing: Bool { project != nil }
    
    var body: some View {
        NavigationView {
            ZStack {
                Color.background
                    .ignoresSafeArea()
                
                VStack(spacing: 0) {
                    ScrollView {
                        VStack(spacing: 16) {
                            // 项目名称
                            FormTextField(
                                label: "career.project.name".localized,
                                placeholder: "career.project.name_placeholder".localized,
                                text: $name
                            )
                            
                            // 担任角色
                            FormTextField(
                                label: "career.project.role".localized,
                                placeholder: "career.project.role_placeholder".localized,
                                text: $role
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
                                        parseDate(endDate)
                                        showEndDatePicker = true
                                    }) {
                                        HStack {
                                            Text(endDate.isEmpty ? "career.date.select".localized : formatDateDisplay(endDate))
                                                .font(.system(size: 15))
                                                .foregroundColor(endDate.isEmpty ? Color.tertiaryText : Color.primaryText)
                                            
                                            Spacer()
                                            
                                            Image(systemName: "calendar")
                                                .foregroundColor(Color.tertiaryText)
                                        }
                                        .padding(12)
                                        .background(Color.tertiaryBackground)
                                        .cornerRadius(10)
                                    }
                                }
                            }
                            .padding(16)
                            .background(Color.secondaryBackground)
                            .cornerRadius(12)
                            
                            // 项目描述
                            VStack(alignment: .leading, spacing: 8) {
                                Text("career.project.description".localized)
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
                            
                            // 技术栈
                            VStack(alignment: .leading, spacing: 8) {
                                Text("career.project.tech_stack".localized)
                                    .font(.system(size: 14))
                                    .foregroundColor(Color.secondaryText)
                                
                                HStack(spacing: 10) {
                                    TextField("career.project.tech_placeholder".localized, text: $techInput)
                                        .font(.system(size: 15))
                                        .padding(12)
                                        .background(Color.tertiaryBackground)
                                        .cornerRadius(10)
                                    
                                    Button(action: addTech) {
                                        Text("common.add".localized)
                                            .font(.system(size: 15))
                                            .foregroundColor(.white)
                                            .padding(.horizontal, 16)
                                            .frame(height: 44)
                                            .background(techInput.trimmingCharacters(in: .whitespaces).isEmpty ? Color.gray : Color.primaryAccent)
                                            .cornerRadius(10)
                                    }
                                    .disabled(techInput.trimmingCharacters(in: .whitespaces).isEmpty)
                                }
                                
                                if !techStack.isEmpty {
                                    FlowLayout(spacing: CGFloat(6)) {
                                        ForEach(Array(techStack.enumerated()), id: \.offset) { index, tech in
                                            HStack(spacing: 4) {
                                                Text(tech)
                                                    .font(.system(size: 13))
                                                    .foregroundColor(Color.primaryAccent)
                                                
                                                Button(action: {
                                                    techStack.remove(at: index)
                                                }) {
                                                    Image(systemName: "xmark")
                                                        .font(.system(size: 10))
                                                        .foregroundColor(Color.primaryAccent)
                                                }
                                            }
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 5)
                                            .background(Color.primaryAccent.opacity(0.1))
                                            .cornerRadius(14)
                                        }
                                    }
                                    .padding(.top, 8)
                                }
                            }
                            .padding(16)
                            .background(Color.secondaryBackground)
                            .cornerRadius(12)
                            
                            // 项目亮点
                            VStack(alignment: .leading, spacing: 8) {
                                Text("career.project.highlights".localized)
                                    .font(.system(size: 14))
                                    .foregroundColor(Color.secondaryText)
                                
                                HStack(spacing: 10) {
                                    TextField("career.project.highlight_placeholder".localized, text: $highlightInput)
                                        .font(.system(size: 15))
                                        .padding(12)
                                        .background(Color.tertiaryBackground)
                                        .cornerRadius(10)
                                    
                                    Button(action: addHighlight) {
                                        Text("common.add".localized)
                                            .font(.system(size: 15))
                                            .foregroundColor(.white)
                                            .padding(.horizontal, 16)
                                            .frame(height: 44)
                                            .background(highlightInput.trimmingCharacters(in: .whitespaces).isEmpty ? Color.gray : Color.primaryAccent)
                                            .cornerRadius(10)
                                    }
                                    .disabled(highlightInput.trimmingCharacters(in: .whitespaces).isEmpty)
                                }
                                
                                if !highlights.isEmpty {
                                    VStack(alignment: .leading, spacing: 8) {
                                        ForEach(Array(highlights.enumerated()), id: \.offset) { index, item in
                                            HStack {
                                                Text("• \(item)")
                                                    .font(.system(size: 14))
                                                    .foregroundColor(Color.primaryText)
                                                
                                                Spacer()
                                                
                                                Button(action: {
                                                    highlights.remove(at: index)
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
                            
                            // 项目链接
                            FormTextField(
                                label: "career.project.link".localized,
                                placeholder: "https://...",
                                text: $link
                            )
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
                            .background(name.trimmingCharacters(in: .whitespaces).isEmpty ? Color.gray : Color.primaryAccent)
                            .cornerRadius(25)
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 34)
                }
            }
            .navigationTitle(isEditing ? "career.project.edit".localized : "career.project.add".localized)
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
            if let proj = project {
                name = proj.name
                role = proj.role
                startDate = proj.startDate
                endDate = proj.endDate
                description = proj.description
                highlights = proj.highlights
                techStack = proj.techStack
                link = proj.link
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
    
    private func addTech() {
        let text = techInput.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return }
        techStack.append(text)
        techInput = ""
    }
    
    private func addHighlight() {
        let text = highlightInput.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return }
        highlights.append(text)
        highlightInput = ""
    }
    
    private func save() {
        var proj = project ?? Project()
        proj.name = name
        proj.role = role
        proj.startDate = startDate
        proj.endDate = endDate
        proj.description = description
        proj.highlights = highlights
        proj.techStack = techStack
        proj.link = link
        onSave(proj)
    }
}
