//
//  AIPersonaSelectionView.swift
//  JobPal
//
//  AI Persona selection view for choosing chat personality
//

import SwiftUI

struct AIPersonaSelectionView: View {
    @ObservedObject var viewModel: AIChatViewModel
    @Binding var isPresented: Bool
    @State private var selectedPersona: AIPersonaType
    
    init(viewModel: AIChatViewModel, isPresented: Binding<Bool>) {
        self.viewModel = viewModel
        self._isPresented = isPresented
        self._selectedPersona = State(initialValue: viewModel.selectedPersona)
    }
    
    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 16) {
                    // Header description
                    VStack(spacing: 8) {
                        Text("ai.persona.title".localized)
                            .font(.system(size: 22, weight: .bold))
                            .foregroundColor(.primaryText)
                        
                        Text("ai.persona.subtitle".localized)
                            .font(.system(size: 14))
                            .foregroundColor(.secondaryText)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 20)
                    }
                    .padding(.top, 8)
                    
                    // Persona grid
                    LazyVGrid(columns: [
                        GridItem(.flexible(), spacing: 12),
                        GridItem(.flexible(), spacing: 12)
                    ], spacing: 12) {
                        ForEach(AIPersonaType.allCases) { persona in
                            PersonaCard(
                                persona: persona,
                                isSelected: selectedPersona == persona
                            ) {
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                                    selectedPersona = persona
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    
                    // Current selection preview with theme
                    ThemedPreviewSection(persona: selectedPersona)
                    
                    Spacer(minLength: 80)
                }
                .padding(.bottom, 16)
            }
            .background(Color.background)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("common.cancel".localized) {
                        isPresented = false
                    }
                    .foregroundColor(.secondaryText)
                }
                
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        viewModel.changePersona(to: selectedPersona)
                        isPresented = false
                    } label: {
                        Text("common.confirm".localized)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(.primaryAccent)
                    }
                }
            }
        }
    }
}

// MARK: - Themed Preview Section

struct ThemedPreviewSection: View {
    let persona: AIPersonaType
    
    private var theme: AIThemeConfig {
        persona.themeConfig
    }
    
    var body: some View {
        VStack(spacing: 12) {
            Text("ai.persona.preview".localized)
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(.secondaryText)
            
            // Persona voice preview
            HStack {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        ZStack {
                            Circle()
                                .fill(theme.avatarGradient)
                                .frame(width: 24, height: 24)
                            
                            Image(systemName: persona.icon)
                                .font(.system(size: 10, weight: .medium))
                                .foregroundColor(.white)
                        }
                        
                        Text(persona.displayName)
                            .font(.system(size: 13, weight: .semibold, design: theme.fontStyle.design))
                            .foregroundColor(.primaryText)
                    }
                    
                    Text(persona.profile.sampleLine)
                        .font(.system(size: 14, weight: theme.fontStyle.weight, design: theme.fontStyle.design))
                        .foregroundColor(.primaryText)
                        .lineSpacing(4)
                }
                .padding(14)
                .background(theme.bubbleBackgroundColor)
                .overlay(
                    RoundedRectangle(cornerRadius: theme.bubbleStyle.cornerRadius)
                        .stroke(theme.bubbleBorderColor, lineWidth: theme.bubbleStyle.borderWidth)
                )
                .cornerRadius(theme.bubbleStyle.cornerRadius)
                .shadow(
                    color: theme.bubbleShadow,
                    radius: theme.bubbleStyle.shadowRadius,
                    x: 0,
                    y: 2
                )
                
                Spacer()
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("ai.persona.recommend.stage".localized)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.secondaryText)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(persona.stageFitLabels, id: \.self) { stage in
                            Text(stage)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundColor(theme.primaryColor)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(theme.primaryColor.opacity(0.12))
                                .cornerRadius(8)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            VStack(alignment: .leading, spacing: 8) {
                ForEach(AIPersonaPreviewScenario.allCases) { scenario in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(scenario.title)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(.secondaryText)
                        Text(persona.previewReply(for: scenario))
                            .font(.system(size: 12))
                            .foregroundColor(.primaryText)
                            .lineSpacing(2)
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.secondaryBackground.opacity(0.7))
                    .cornerRadius(10)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .animation(.easeInOut(duration: theme.transitionDuration), value: persona)
    }
}

// MARK: - Persona Card

struct PersonaCard: View {
    let persona: AIPersonaType
    let isSelected: Bool
    let action: () -> Void
    
    private var theme: AIThemeConfig {
        persona.themeConfig
    }
    
    var body: some View {
        Button(action: action) {
            VStack(spacing: 10) {
                // Icon with themed gradient background
                ZStack {
                    Circle()
                        .fill(
                            isSelected
                                ? theme.avatarGradient
                                : LinearGradient(colors: [persona.color.opacity(0.15), persona.color.opacity(0.1)], startPoint: .topLeading, endPoint: .bottomTrailing)
                        )
                        .frame(width: 50, height: 50)
                    
                    Image(systemName: persona.icon)
                        .font(.system(size: 22, weight: .medium))
                        .foregroundColor(isSelected ? .white : persona.color)
                }
                .shadow(
                    color: isSelected ? persona.color.opacity(0.3) : Color.clear,
                    radius: 6, x: 0, y: 3
                )
                
                // Name with theme font
                Text(persona.displayName)
                    .font(.system(size: 14, weight: .semibold, design: theme.fontStyle.design))
                    .foregroundColor(.primaryText)
                    .lineLimit(1)
                
                // Description
                Text(persona.description)
                    .font(.system(size: 11, design: theme.fontStyle.design))
                    .foregroundColor(.secondaryText)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)

                Text(persona.profile.sampleLine)
                    .font(.system(size: 10))
                    .foregroundColor(.secondaryText)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .padding(.horizontal, 12)
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(isSelected ? theme.headerBackgroundColor : Color.secondaryBackground)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .stroke(isSelected ? persona.color : Color.clear, lineWidth: 2)
            )
            .shadow(
                color: isSelected ? persona.color.opacity(0.2) : Color.clear,
                radius: 8, x: 0, y: 4
            )
        }
        .buttonStyle(ScaleButtonStyle())
    }
}

// MARK: - Persona Badge (for display in header)

struct PersonaBadge: View {
    let persona: AIPersonaType
    let showLabel: Bool
    
    init(persona: AIPersonaType, showLabel: Bool = true) {
        self.persona = persona
        self.showLabel = showLabel
    }
    
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: persona.icon)
                .font(.system(size: 10, weight: .medium))
                .foregroundColor(persona.color)
            
            if showLabel {
                Text(persona.displayName)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.primaryText)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(
            Capsule()
                .fill(persona.color.opacity(0.12))
        )
    }
}

// MARK: - Preview

#Preview {
    AIPersonaSelectionView(
        viewModel: AIChatViewModel(),
        isPresented: .constant(true)
    )
}

private extension AIPersonaPreviewScenario {
    var title: String {
        switch self {
        case .findJob:
            return "ai.persona.preview.findjob".localized
        case .anxious:
            return "ai.persona.preview.anxious".localized
        case .compareOffer:
            return "ai.persona.preview.offer".localized
        }
    }
}
