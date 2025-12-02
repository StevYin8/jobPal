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
                    
                    // Current selection preview
                    VStack(spacing: 12) {
                        Text("ai.persona.preview".localized)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(.secondaryText)
                        
                        // Preview bubble
                        HStack {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack(spacing: 6) {
                                    Image(systemName: selectedPersona.icon)
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundColor(selectedPersona.color)
                                    
                                    Text(selectedPersona.displayName)
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundColor(.primaryText)
                                }
                                
                                Text(selectedPersona.welcomeMessage)
                                    .font(.system(size: 14))
                                    .foregroundColor(.primaryText)
                                    .lineSpacing(4)
                            }
                            .padding(14)
                            .background(Color.tertiaryBackground)
                            .cornerRadius(16)
                            
                            Spacer()
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    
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

// MARK: - Persona Card

struct PersonaCard: View {
    let persona: AIPersonaType
    let isSelected: Bool
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            VStack(spacing: 10) {
                // Icon with background
                ZStack {
                    Circle()
                        .fill(persona.color.opacity(0.15))
                        .frame(width: 50, height: 50)
                    
                    Image(systemName: persona.icon)
                        .font(.system(size: 22, weight: .medium))
                        .foregroundColor(persona.color)
                }
                
                // Name
                Text(persona.displayName)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.primaryText)
                    .lineLimit(1)
                
                // Description
                Text(persona.description)
                    .font(.system(size: 11))
                    .foregroundColor(.secondaryText)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .padding(.horizontal, 12)
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(Color.secondaryBackground)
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
