import SwiftUI

// MARK: - SuggestionListView
/// 建议补充项列表视图
struct SuggestionListView: View {
    @Binding var suggestions: [SuggestedItem]
    let onAccept: (SuggestedItem) -> Void
    let onEdit: (SuggestedItem) -> Void
    let onReject: (SuggestedItem) -> Void
    
    @State private var selectedSection: SuggestedSection?
    @State private var showingEditSheet = false
    @State private var editingItem: SuggestedItem?
    @State private var editedContent = ""
    
    var body: some View {
        VStack(spacing: 0) {
            // 筛选标签
            sectionFilter
            
            // 列表
            if filteredSuggestions.isEmpty {
                emptyState
            } else {
                suggestionList
            }
        }
        .navigationTitle("建议补充项")
        .sheet(isPresented: $showingEditSheet) {
            if let item = editingItem {
                EditSuggestionView(
                    suggestion: item,
                    editedContent: $editedContent,
                    onSave: {
                        if let index = suggestions.firstIndex(where: { $0.id == item.id }) {
                            suggestions[index].acceptWithEdit(editedContent)
                        }
                        showingEditSheet = false
                    }
                )
            }
        }
    }
    
    // MARK: - Section Filter
    
    private var sectionFilter: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                SuggestionFilterChip(
                    title: "全部",
                    count: suggestions.filter { $0.status == .pending }.count,
                    isSelected: selectedSection == nil
                ) {
                    selectedSection = nil
                }
                
                ForEach(SuggestedSection.allCases, id: \.self) { section in
                    let count = suggestions.filter { $0.section == section && $0.status == .pending }.count
                    if count > 0 {
                        SuggestionFilterChip(
                            title: section.displayName,
                            count: count,
                            isSelected: selectedSection == section
                        ) {
                            selectedSection = section
                        }
                    }
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
        }
        .background(Color(.systemGroupedBackground))
    }
    
    // MARK: - Suggestion List
    
    private var suggestionList: some View {
        List {
            ForEach(groupedSuggestions.keys.sorted(by: { $0.displayName < $1.displayName }), id: \.self) { section in
                Section(header: Text(section.displayName)) {
                    ForEach(groupedSuggestions[section] ?? []) { item in
                        SuggestionItemRow(
                            item: item,
                            onAccept: { onAccept(item) },
                            onEdit: {
                                editingItem = item
                                editedContent = item.content
                                showingEditSheet = true
                            },
                            onReject: { onReject(item) }
                        )
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
    }
    
    // MARK: - Empty State
    
    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 60))
                .foregroundColor(.green)
            
            Text("暂无待处理建议")
                .font(.headline)
            
            Text("您的简历内容已较为完整")
                .font(.subheadline)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.systemGroupedBackground))
    }
    
    // MARK: - Helpers
    
    private var filteredSuggestions: [SuggestedItem] {
        let pending = suggestions.filter { $0.status == .pending }
        if let section = selectedSection {
            return pending.filter { $0.section == section }
        }
        return pending
    }
    
    private var groupedSuggestions: [SuggestedSection: [SuggestedItem]] {
        Dictionary(grouping: filteredSuggestions, by: { $0.section })
    }
}

// MARK: - Suggestion Filter Chip

struct SuggestionFilterChip: View {
    let title: String
    let count: Int
    let isSelected: Bool
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Text(title)
                if count > 0 {
                    Text("\(count)")
                        .font(.caption)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(isSelected ? Color.white : Color.accentColor)
                        .foregroundColor(isSelected ? Color.accentColor : .white)
                        .clipShape(Capsule())
                }
            }
            .font(.subheadline)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(isSelected ? Color.accentColor : Color(.secondarySystemBackground))
            .foregroundColor(isSelected ? .white : .primary)
            .clipShape(Capsule())
        }
    }
}

// MARK: - Suggestion Item Row

struct SuggestionItemRow: View {
    let item: SuggestedItem
    let onAccept: () -> Void
    let onEdit: () -> Void
    let onReject: () -> Void
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // 类型和状态
            HStack {
                Label(item.type.displayName, systemImage: item.type.icon)
                    .font(.caption)
                    .foregroundColor(.accentColor)
                
                Spacer()
                
                Text(item.status.displayName)
                    .font(.caption)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(statusColor.opacity(0.1))
                    .foregroundColor(statusColor)
                    .clipShape(Capsule())
            }
            
            // 建议内容
            Text(item.content)
                .font(.body)
            
            // 原因说明
            Text(item.reason)
                .font(.caption)
                .foregroundColor(.secondary)
            
            // 操作按钮
            if item.status == .pending {
                HStack(spacing: 12) {
                    Button(action: onAccept) {
                        Label("接受", systemImage: "checkmark")
                            .font(.caption)
                    }
                    .buttonStyle(.borderedProminent)
                    
                    Button(action: onEdit) {
                        Label("编辑", systemImage: "pencil")
                            .font(.caption)
                    }
                    .buttonStyle(.bordered)
                    
                    Button(action: onReject) {
                        Label("忽略", systemImage: "xmark")
                            .font(.caption)
                    }
                    .buttonStyle(.bordered)
                    .foregroundColor(.red)
                }
                .padding(.top, 4)
            }
        }
        .padding(.vertical, 4)
    }
    
    private var statusColor: Color {
        switch item.status {
        case .pending: return .orange
        case .accepted: return .green
        case .editedThenAccepted: return .blue
        case .rejected: return .red
        }
    }
}

// MARK: - Edit Suggestion View

struct EditSuggestionView: View {
    let suggestion: SuggestedItem
    @Binding var editedContent: String
    let onSave: () -> Void
    
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        NavigationView {
            Form {
                Section("原始建议") {
                    Text(suggestion.content)
                        .foregroundColor(.secondary)
                }
                
                Section("编辑后内容") {
                    TextEditor(text: $editedContent)
                        .frame(minHeight: 100)
                }
                
                Section("建议原因") {
                    Text(suggestion.reason)
                        .foregroundColor(.secondary)
                }
            }
            .navigationTitle("编辑建议")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") {
                        dismiss()
                    }
                }
                
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        onSave()
                    }
                    .disabled(editedContent.isEmpty)
                }
            }
        }
    }
}

// MARK: - Preview

#Preview {
    NavigationView {
        SuggestionListView(
            suggestions: .constant([
                SuggestedItem(
                    section: .workExperience,
                    type: .add,
                    content: "建议添加工作成就：提升了用户转化率 25%",
                    reason: "量化成就能显著提升简历说服力"
                ),
                SuggestedItem(
                    section: .projects,
                    type: .complete,
                    content: "请为项目添加技术栈",
                    reason: "技术栈有助于HR快速匹配岗位要求"
                )
            ]),
            onAccept: { _ in },
            onEdit: { _ in },
            onReject: { _ in }
        )
    }
}