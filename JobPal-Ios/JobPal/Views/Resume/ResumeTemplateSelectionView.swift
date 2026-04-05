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
            
            Text("这里选择的是最终简历版式与成品效果。每个模板都能预览最终会呈现出来的结构与示例内容。")
                .font(.system(size: 14))
                .foregroundColor(Color.secondaryText)
                .lineSpacing(4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    
    private func templateCard(template: ResumeTemplate) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(template.displayName)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(Color.primaryText)
                    Text(template.previewHeadline)
                        .font(.system(size: 12))
                        .foregroundColor(Color.secondaryText)
                        .lineSpacing(3)
                }

                Spacer()

                Image(systemName: selectedTemplate == template ? "checkmark.circle.fill" : "circle")
                    .foregroundColor(selectedTemplate == template ? .primaryAccent : .tertiaryText)
            }
            
            Text(template.description)
                .font(.system(size: 12))
                .foregroundColor(Color.secondaryText)
                .lineSpacing(3)

            VStack(alignment: .leading, spacing: 6) {
                Text("适用场景")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(Color.secondaryText)
                Text(template.recommendedFor)
                    .font(.system(size: 12))
                    .foregroundColor(Color.primaryText)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("成品效果预览")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(Color.secondaryText)
                ForEach(template.previewSections, id: \.self) { line in
                    HStack(alignment: .top, spacing: 6) {
                        Circle()
                            .fill(Color.primaryAccent)
                            .frame(width: 5, height: 5)
                            .padding(.top, 6)
                        Text(line)
                            .font(.system(size: 12))
                            .foregroundColor(Color.primaryText)
                    }
                }
            }

            Text(template.previewSnippet)
                .font(.system(size: 12))
                .foregroundColor(Color.primaryText)
                .lineSpacing(4)
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.white)
                .cornerRadius(8)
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