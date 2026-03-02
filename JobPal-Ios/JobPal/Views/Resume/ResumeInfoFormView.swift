import SwiftUI

struct ResumeInfoFormView: View {
    @Environment(\.presentationMode) var presentationMode
    @ObservedObject var viewModel: ResumeBuilderViewModel
    
    var onSave: (ResumeInfo) -> Void
    
    var body: some View {
        NavigationView {
            Form {
                Section("个人信息") {
                    TextField("姓名", text: $viewModel.resumeInfo.name)
                    TextField("电话", text: $viewModel.resumeInfo.phone)
                    TextField("邮箱", text: $viewModel.resumeInfo.email)
                    TextField("地址", text: $viewModel.resumeInfo.address)
                }
                
                Section("求职意向") {
                    TextField("目标职位", text: $viewModel.resumeInfo.targetPosition)
                    TextField("期望薪资", text: $viewModel.resumeInfo.expectedSalary)
                    TextField("工作地点", text: $viewModel.resumeInfo.workLocation)
                    TextField("行业领域", text: $viewModel.resumeInfo.industry)
                }
                
                Section("教育背景") {
                    ForEach(viewModel.resumeInfo.education, id: \.id) { education in
                        VStack(alignment: .leading) {
                            Text(education.school)
                                .font(.headline)
                            Text("\(education.degree) - \(education.major)")
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                            Text("\(education.startDate) - \(education.endDate)")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                    .onDelete(perform: deleteEducation)
                    
                    Button("添加教育经历") {
                        viewModel.addEducation()
                    }
                }
                
                Section("工作经验") {
                    ForEach(viewModel.resumeInfo.workExperience, id: \.id) { experience in
                        VStack(alignment: .leading) {
                            Text(experience.company)
                                .font(.headline)
                            Text(experience.position)
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                            Text("\(experience.startDate) - \(experience.endDate)")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            Text(experience.description)
                                .font(.body)
                                .foregroundColor(.primary)
                        }
                    }
                    .onDelete(perform: deleteWorkExperience)
                    
                    Button("添加工作经验") {
                        viewModel.addWorkExperience()
                    }
                }
                
                Section("项目经验") {
                    ForEach(viewModel.resumeInfo.projects, id: \.id) { project in
                        VStack(alignment: .leading) {
                            Text(project.name)
                                .font(.headline)
                            Text(project.role)
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                            Text(project.description)
                                .font(.body)
                                .foregroundColor(.primary)
                        }
                    }
                    .onDelete(perform: deleteProject)
                    
                    Button("添加项目经验") {
                        viewModel.addProject()
                    }
                }
            }
            .navigationBarTitle("简历信息", displayMode: .inline)
            .navigationBarItems(
                leading: Button("取消") {
                    presentationMode.wrappedValue.dismiss()
                },
                trailing: Button("保存") {
                    onSave(viewModel.resumeInfo)
                    presentationMode.wrappedValue.dismiss()
                }
            )
        }
    }
    
    private func deleteEducation(at offsets: IndexSet) {
        viewModel.deleteEducation(at: offsets)
    }
    
    private func deleteWorkExperience(at offsets: IndexSet) {
        viewModel.deleteWorkExperience(at: offsets)
    }
    
    private func deleteProject(at offsets: IndexSet) {
        viewModel.deleteProject(at: offsets)
    }
}

struct ResumeInfoFormView_Previews: PreviewProvider {
    static var previews: some View {
        ResumeInfoFormView(
            viewModel: ResumeBuilderViewModel(),
            onSave: { _ in }
        )
    }
}