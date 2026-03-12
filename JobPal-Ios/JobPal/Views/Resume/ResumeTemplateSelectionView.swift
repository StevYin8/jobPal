import SwiftUI

struct ResumeTemplateSelectionView: View {
    @Environment(\.presentationMode) private var presentationMode
    
    @Binding var selectedTemplate: ResumeTemplate?
    
    var onConfirm: () -> Void
    
    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 24) {
                    headerSection
                    
                    ForEach(ResumeTemplate.allCases, id: \.self) { template in
                        templateCard(template: template)
                            .onTapGesture {
                                selectedTemplate = template
                            }
                    }
                    
                    Spacer(minLength: 0)
                }
                .padding(.top, 16)
                .padding(.horizontal, 16)
            }
            .background(Color.background.edgesIgnoringSafeArea(.all))
            .navigationBarTitle("选择简历模板", displayMode: .inline)
            .navigationBarItems(
                leading: Button("取消") {
                    presentationMode.wrappedValue.dismiss()
                },
                trailing: Button("确认") {
                    onConfirm()
                }
                .disabled(selectedTemplate == nil)
            )
        }
    }
    
    private var headerSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("选择适合你的简历模板")
                .font(.system(size: 24, weight: .bold))
                .foregroundColor(Color.primaryText)
            
            Text("不同的模板适合不同的求职场景，选择后可以随时切换")
                .font(.system(size: 14))
                .foregroundColor(Color.secondaryText)
                .lineSpacing(4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    
    private func templateCard(template: ResumeTemplate) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: selectedTemplate == template ? "checkmark.circle.fill" : "circle")
                    .foregroundColor(selectedTemplate == template ? .primaryAccent : .tertiaryText)
                
                Text(template.displayName)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(Color.primaryText)
                
                Spacer()
            }
            
            Text(template.description)
                .font(.system(size: 12))
                .foregroundColor(Color.secondaryText)
                .lineSpacing(3)
            
            if !template.tags.isEmpty {
                HStack {
                    ForEach(template.tags, id: \.self) { tag in
                        Text(tag)
                            .font(.system(size: 10, weight: .medium))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.primaryAccent.opacity(0.1))
                            .foregroundColor(.primaryAccent)
                            .cornerRadius(4)
                    }
                    Spacer()
                }
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(hex: "F5F5F5"))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(selectedTemplate == template ? Color.primaryAccent : Color.clear, lineWidth: 2)
                )
        )
    }
}

struct ResumeTemplateSelectionView_Previews: PreviewProvider {
    static var previews: some View {
        ResumeTemplateSelectionView(
            selectedTemplate: .constant(nil),
            onConfirm: {}
        )
    }
}