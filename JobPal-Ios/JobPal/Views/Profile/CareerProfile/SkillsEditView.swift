import SwiftUI

struct SkillsEditView: View {
    @Environment(\.presentationMode) var presentationMode
    @StateObject private var service = CareerProfileService.shared
    
    @State private var skills: [Skill] = []
    @State private var customSkillInput: String = ""
    @State private var isSaving = false
    @State private var showLevelSheet = false
    @State private var editingSkillIndex: Int = -1
    
    var body: some View {
        ZStack {
            Color.background
                .ignoresSafeArea()
            
            VStack(spacing: 0) {
                ScrollView {
                    VStack(spacing: 16) {
                        // 已添加的技能
                        if !skills.isEmpty {
                            VStack(alignment: .leading, spacing: 12) {
                                Text("career.skills.added".localized)
                                    .font(.system(size: 14))
                                    .foregroundColor(Color.secondaryText)
                                
                                FlowLayout(spacing: CGFloat(4)) {
                                    ForEach(Array(skills.enumerated()), id: \.element.id) { index, skill in
                                        HStack(spacing: 6) {
                                            Text(skill.name)
                                                .font(.system(size: 14))
                                                .foregroundColor(.white)
                                                .onTapGesture {
                                                    editingSkillIndex = index
                                                    showLevelSheet = true
                                                }
                                            
                                            Button(action: {
                                                removeSkill(at: index)
                                            }) {
                                                Image(systemName: "xmark")
                                                    .font(.system(size: 12))
                                                    .foregroundColor(.white)
                                            }
                                        }
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 7)
                                        .background(Color.primaryAccent)
                                        .cornerRadius(18)
                                    }
                                }
                            }
                            .padding(16)
                            .background(Color.secondaryBackground)
                            .cornerRadius(12)
                        }
                        
                        // 自定义添加
                        VStack(alignment: .leading, spacing: 8) {
                            Text("career.skills.add".localized)
                                .font(.system(size: 14))
                                .foregroundColor(Color.secondaryText)
                            
                            HStack(spacing: 10) {
                                TextField("career.skills.input_placeholder".localized, text: $customSkillInput)
                                    .font(.system(size: 15))
                                    .padding(12)
                                    .background(Color.tertiaryBackground)
                                    .cornerRadius(10)
                                
                                Button(action: addCustomSkill) {
                                    Text("common.add".localized)
                                        .font(.system(size: 15))
                                        .foregroundColor(.white)
                                        .padding(.horizontal, 20)
                                        .frame(height: 44)
                                        .background(customSkillInput.trimmingCharacters(in: .whitespaces).isEmpty ? Color.gray : Color.primaryAccent)
                                        .cornerRadius(10)
                                }
                                .disabled(customSkillInput.trimmingCharacters(in: .whitespaces).isEmpty)
                            }
                        }
                        .padding(16)
                        .background(Color.secondaryBackground)
                        .cornerRadius(12)
                        
                        // 推荐技能
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                Text("career.skills.recommended".localized)
                                    .font(.system(size: 14))
                                    .foregroundColor(Color.secondaryText)
                                
                                if !service.profile.headline.isEmpty {
                                    Text("(\(service.profile.headline))")
                                        .font(.system(size: 12))
                                        .foregroundColor(Color.tertiaryText)
                                }
                            }
                            
                            FlowLayout(spacing: CGFloat(8)) {
                                ForEach(PRESET_SKILLS, id: \.self) { skillName in
                                    let isSelected = skills.contains { $0.name == skillName }
                                    
                                    Button(action: {
                                        toggleSkill(skillName)
                                    }) {
                                        Text(skillName)
                                            .font(.system(size: 14))
                                            .foregroundColor(isSelected ? .white : Color.primaryText)
                                            .padding(.horizontal, 14)
                                            .padding(.vertical, 7)
                                            .background(isSelected ? Color.primaryAccent : Color.tertiaryBackground)
                                            .cornerRadius(18)
                                    }
                                }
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
        .navigationTitle("career.skills.title".localized)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            skills = service.profile.skills
        }
        .sheet(isPresented: $showLevelSheet) {
            SkillLevelSheet(
                skill: editingSkillIndex >= 0 && editingSkillIndex < skills.count ? skills[editingSkillIndex] : Skill(),
                onSelect: { level in
                    if editingSkillIndex >= 0 && editingSkillIndex < skills.count {
                        skills[editingSkillIndex].level = level
                    }
                    showLevelSheet = false
                }
            )
            .presentationDetents([.height(400)])
        }
    }
    
    private func addCustomSkill() {
        let name = customSkillInput.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        guard !skills.contains(where: { $0.name == name }) else { return }
        
        skills.append(Skill(name: name, level: 3, category: ""))
        customSkillInput = ""
    }
    
    private func removeSkill(at index: Int) {
        skills.remove(at: index)
    }
    
    private func toggleSkill(_ name: String) {
        if let index = skills.firstIndex(where: { $0.name == name }) {
            skills.remove(at: index)
        } else {
            skills.append(Skill(name: name, level: 3, category: ""))
        }
    }
    
    private func saveData() {
        isSaving = true
        service.updateSkills(skills)
        
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            isSaving = false
            presentationMode.wrappedValue.dismiss()
        }
    }
}

// MARK: - 技能等级选择
struct SkillLevelSheet: View {
    let skill: Skill
    let onSelect: (Int) -> Void
    
    var body: some View {
        VStack(spacing: 0) {
            // 拖拽指示器
            RoundedRectangle(cornerRadius: 2)
                .fill(Color.gray.opacity(0.3))
                .frame(width: 40, height: 4)
                .padding(.top, 12)
            
            Text("career.skills.select_level".localized)
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(Color.primaryText)
                .padding(.top, 20)
                .padding(.bottom, 20)
            
            ForEach(1...5, id: \.self) { level in
                Button(action: {
                    onSelect(level)
                }) {
                    HStack {
                        Text(levelText(level))
                            .font(.system(size: 16))
                            .foregroundColor(skill.level == level ? Color.primaryAccent : Color.primaryText)
                            .fontWeight(skill.level == level ? .medium : .regular)
                        
                        Spacer()
                        
                        HStack(spacing: 2) {
                            ForEach(1...5, id: \.self) { star in
                                Text(star <= level ? "★" : "☆")
                                    .font(.system(size: 16))
                                    .foregroundColor(star <= level ? Color(hex: "FFD700") : Color.gray.opacity(0.3))
                            }
                        }
                        
                        if skill.level == level {
                            Image(systemName: "checkmark")
                                .font(.system(size: 16))
                                .foregroundColor(Color.primaryAccent)
                                .padding(.leading, 12)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 16)
                    .background(skill.level == level ? Color.primaryAccent.opacity(0.1) : Color.clear)
                    .cornerRadius(8)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
            }
            
            Spacer()
        }
        .background(Color.secondaryBackground)
    }
    
    private func levelText(_ level: Int) -> String {
        switch level {
        case 1: return "career.skill.level.beginner".localized
        case 2: return "career.skill.level.familiar".localized
        case 3: return "career.skill.level.proficient".localized
        case 4: return "career.skill.level.expert".localized
        case 5: return "career.skill.level.master".localized
        default: return ""
        }
    }
}
