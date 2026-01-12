import SwiftUI

struct BasicInfoEditView: View {
    @Environment(\.presentationMode) var presentationMode
    @StateObject private var service = CareerProfileService.shared
    
    @State private var headline: String = ""
    @State private var bio: String = ""
    @State private var location: String = ""
    @State private var yearsOfExperience: Int = 0
    @State private var isSaving = false
    
    var body: some View {
        ZStack {
            Color.background
                .ignoresSafeArea()
            
            VStack(spacing: 0) {
                ScrollView {
                    VStack(spacing: 16) {
                        // 职业头衔
                        VStack(alignment: .leading, spacing: 8) {
                            Text("career.basic_info.headline".localized)
                                .font(.system(size: 14))
                                .foregroundColor(Color.secondaryText)
                            
                            TextField("career.basic_info.headline_placeholder".localized, text: $headline)
                                .font(.system(size: 15))
                                .padding(12)
                                .background(Color.tertiaryBackground)
                                .cornerRadius(10)
                        }
                        .padding(16)
                        .background(Color.secondaryBackground)
                        .cornerRadius(12)
                        
                        // 所在城市
                        VStack(alignment: .leading, spacing: 8) {
                            Text("career.basic_info.location".localized)
                                .font(.system(size: 14))
                                .foregroundColor(Color.secondaryText)
                            
                            TextField("career.basic_info.location_placeholder".localized, text: $location)
                                .font(.system(size: 15))
                                .padding(12)
                                .background(Color.tertiaryBackground)
                                .cornerRadius(10)
                        }
                        .padding(16)
                        .background(Color.secondaryBackground)
                        .cornerRadius(12)
                        
                        // 工作年限
                        VStack(alignment: .leading, spacing: 12) {
                            Text("career.basic_info.years".localized)
                                .font(.system(size: 14))
                                .foregroundColor(Color.secondaryText)
                            
                            Text(yearsText)
                                .font(.system(size: 24, weight: .bold))
                                .foregroundColor(Color.primaryAccent)
                            
                            HStack {
                                Text("career.basic_info.fresh".localized)
                                    .font(.system(size: 12))
                                    .foregroundColor(Color.tertiaryText)
                                
                                Slider(value: Binding(
                                    get: { Double(yearsOfExperience) },
                                    set: { yearsOfExperience = Int($0) }
                                ), in: 0...20, step: 1)
                                .accentColor(Color.primaryAccent)
                                
                                Text("20+")
                                    .font(.system(size: 12))
                                    .foregroundColor(Color.tertiaryText)
                            }
                            
                            // 快捷选择
                            FlowLayout(spacing: CGFloat(8)) {
                                ForEach([0, 1, 2, 3, 5, 7, 10, 15, 20], id: \.self) { year in
                                    Button(action: {
                                        yearsOfExperience = year
                                    }) {
                                        Text(getYearsText(year))
                                            .font(.system(size: 13))
                                            .foregroundColor(yearsOfExperience == year ? .white : Color.primaryText)
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 6)
                                            .background(yearsOfExperience == year ? Color.primaryAccent : Color.tertiaryBackground)
                                            .cornerRadius(16)
                                    }
                                }
                            }
                            .padding(.top, 8)
                        }
                        .padding(16)
                        .background(Color.secondaryBackground)
                        .cornerRadius(12)
                        
                        // 个人简介
                        VStack(alignment: .leading, spacing: 8) {
                            Text("career.basic_info.bio".localized)
                                .font(.system(size: 14))
                                .foregroundColor(Color.secondaryText)
                            
                            TextEditor(text: $bio)
                                .font(.system(size: 15))
                                .frame(height: 120)
                                .padding(8)
                                .background(Color.tertiaryBackground)
                                .cornerRadius(10)
                                .scrollContentBackground(.hidden)
                            
                            HStack {
                                Spacer()
                                Text("\(bio.count)/500")
                                    .font(.system(size: 12))
                                    .foregroundColor(Color.tertiaryText)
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
                Button(action: saveData) {
                    Text(isSaving ? "common.saving".localized : "common.save".localized)
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                        .background(Color.primaryAccent)
                        .cornerRadius(25)
                }
                .disabled(isSaving)
                .padding(.horizontal, 20)
                .padding(.bottom, 40)
            }
        }
        .navigationTitle("career.basic_info.title".localized)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            loadData()
        }
    }
    
    private var yearsText: String {
        getYearsText(yearsOfExperience)
    }
    
    private func getYearsText(_ years: Int) -> String {
        if years == 0 { return "career.basic_info.fresh".localized }
        if years >= 20 { return "20+" }
        return "\(years)" + "career.basic_info.years_unit".localized
    }
    
    private func loadData() {
        headline = service.profile.headline
        bio = service.profile.bio
        location = service.profile.location
        yearsOfExperience = service.profile.yearsOfExperience
    }
    
    private func saveData() {
        isSaving = true
        service.updateBasicInfo(
            headline: headline,
            bio: bio,
            location: location,
            yearsOfExperience: yearsOfExperience
        )
        
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            isSaving = false
            presentationMode.wrappedValue.dismiss()
        }
    }
}
