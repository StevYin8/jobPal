import SwiftUI
import UIKit

// 面试形式枚举
enum InterviewForm: CaseIterable, Identifiable, Equatable {
    case online
    case offline
    
    var id: String {
        switch self {
        case .online:
            return "online"
        case .offline:
            return "offline"
        }
    }
    
    var localizedString: String {
        switch self {
        case .online:
            return "addinterview.online".localized
        case .offline:
            return "addinterview.offline".localized
        }
    }
}

struct AddInterviewView: View {
    @EnvironmentObject private var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    let jobId: UUID
    let editingInterview: Interview?
    let rescheduling: Bool
    private let initialDay: Date
    private let initialStart: Date
    private let initialEnd: Date
    @State private var day: Date
    @State private var start: Date
    @State private var end: Date
    @State private var type: InterviewType
    @State private var usesCustomType: Bool
    @State private var customType: String
    @State private var location: String
    @State private var notes: String
    @State private var showingDiscardConfirmation = false

    init(jobId: UUID, editingInterview: Interview? = nil, rescheduling: Bool = false) {
        self.jobId = jobId
        self.editingInterview = editingInterview
        self.rescheduling = rescheduling
        let day = editingInterview?.date ?? Date()
        let start = editingInterview.flatMap { InterviewSchedule.time($0.startTime, on: day) } ?? Date()
        let defaultEnd = start.addingTimeInterval(3600)
        let sameDayEnd = Calendar.current.isDate(defaultEnd, inSameDayAs: start) ? defaultEnd : (Calendar.current.date(bySettingHour: 23, minute: 59, second: 0, of: start) ?? defaultEnd)
        let end = editingInterview.flatMap { InterviewSchedule.time($0.endTime, on: day) } ?? sameDayEnd
        initialDay = day
        initialStart = start
        initialEnd = end
        _day = State(initialValue: day)
        _start = State(initialValue: start)
        _end = State(initialValue: end)
        _type = State(initialValue: editingInterview?.type ?? .video)
        _usesCustomType = State(initialValue: !(editingInterview?.customTypeName ?? "").isEmpty)
        _customType = State(initialValue: editingInterview?.customTypeName ?? "")
        _location = State(initialValue: editingInterview?.location ?? "")
        _notes = State(initialValue: editingInterview?.notes ?? "")
    }

    private var job: Job? { dataManager.getJob(byId: jobId) }
    private var interval: DateInterval? { InterviewSchedule.interval(on: day, start: start, end: end) }
    private var canSave: Bool {
        job?.isArchived == false && (editingInterview != nil || dataManager.canAddInterview(forJobId: jobId)) && interval != nil && (!usesCustomType || !customType.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }
    private var hasChanges: Bool {
        guard let original = editingInterview else {
            return !Calendar.current.isDate(day, inSameDayAs: initialDay) ||
                InterviewSchedule.string(start) != InterviewSchedule.string(initialStart) ||
                InterviewSchedule.string(end) != InterviewSchedule.string(initialEnd) ||
                type != .video || usesCustomType || !location.isEmpty || !notes.isEmpty
        }
        return day != original.date || InterviewSchedule.string(start) != original.startTime ||
            InterviewSchedule.string(end) != original.endTime || type != original.type ||
            (usesCustomType ? customType : "") != original.customTypeName || location != original.location || notes != original.notes
    }

    var body: some View {
        Form {
            Section {
                if let job {
                    LabeledContent("jojo.interview.company".localized, value: job.companyName)
                    LabeledContent("jojo.interview.role".localized, value: job.position)
                } else {
                    Label("jojo.interview.missing.job".localized, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.red)
                }
            }
            if editingInterview == nil && !dataManager.canAddInterview(forJobId: jobId) {
                Section { Text("jojo.detail.interview.limit".localized).font(.subheadline).foregroundStyle(.secondary) }
            }
            Section("jojo.interview.schedule".localized) {
                AccessibleInterviewDatePicker(title: "jojo.interview.day".localized, selection: $day, components: .date, identifier: "tracker.interview.day")
                AccessibleInterviewDatePicker(title: "addinterview.start.time".localized, selection: $start, components: .hourAndMinute, identifier: "tracker.interview.start")
                AccessibleInterviewDatePicker(title: "addinterview.end.time".localized, selection: $end, components: .hourAndMinute, identifier: "tracker.interview.end")
                if interval == nil {
                    Label("jojo.interview.invalid.time".localized, systemImage: "exclamationmark.circle")
                        .font(.footnote).foregroundStyle(.red)
                }
            }
            Section("jojo.interview.format".localized) {
                Picker("jojo.interview.format".localized, selection: $type) {
                    ForEach(InterviewType.allCases) { Text($0.displayName).tag($0) }
                }
                Toggle("jojo.interview.custom".localized, isOn: $usesCustomType)
                if usesCustomType {
                    TextField("jojo.interview.custom.name".localized, text: $customType)
                }
                TextField("jojo.interview.location".localized, text: $location,
                          prompt: Text("jojo.interview.location".localized).foregroundColor(.secondaryText),
                          axis: .vertical)
                    .accessibilityIdentifier("tracker.interview.location")
            }
            Section("jojo.interview.preparation".localized) {
                TextEditor(text: $notes)
                    .frame(minHeight: 120)
                    .accessibilityLabel("jojo.interview.preparation".localized)
                    .accessibilityIdentifier("tracker.interview.notes")
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.background)
        .navigationTitle((editingInterview == nil ? "jojo.interview.add" : "jojo.interview.edit").localized)
        .navigationBarTitleDisplayMode(.inline)
        .interactiveDismissDisabled(hasChanges)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("common.cancel".localized) {
                    if hasChanges { showingDiscardConfirmation = true }
                    else { dismiss() }
                }
                .accessibilityIdentifier("tracker.interview.cancel")
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("profile.save.button".localized, action: save)
                    .disabled(!canSave)
                    .accessibilityIdentifier("tracker.interview.save")
            }
        }
        .confirmationDialog("jojo.profile.discard".localized, isPresented: $showingDiscardConfirmation) {
            Button("jojo.profile.discard.confirm".localized, role: .destructive) { dismiss() }
            Button("common.cancel".localized, role: .cancel) { }
        }
    }

    private func save() {
        guard let job, let interval, canSave else { return }
        var interview = editingInterview ?? Interview(
            id: UUID(), jobId: job.id, companyName: job.companyName, jobTitle: job.position,
            date: interval.start, startTime: InterviewSchedule.string(start), endTime: InterviewSchedule.string(end),
            location: "", type: type, status: .scheduled, customTypeName: "", notes: "", result: .none, feedback: ""
        )
        interview.date = interval.start
        interview.startTime = InterviewSchedule.string(start)
        interview.endTime = InterviewSchedule.string(end)
        interview.type = type
        interview.customTypeName = usesCustomType ? customType.trimmingCharacters(in: .whitespacesAndNewlines) : ""
        interview.location = location.trimmingCharacters(in: .whitespacesAndNewlines)
        interview.notes = notes
        if editingInterview != nil {
            if rescheduling { interview.status = .rescheduled; interview.result = .none }
            dataManager.updateInterview(interview)
        }
        else {
            guard dataManager.canAddInterview(forJobId: job.id) else { return }
            dataManager.addInterview(interview)
        }
        dismiss()
    }
}

// 为面试详情部分设计的卡片组件
struct DetailCardView<Content: View>: View {
    let title: String
    let icon: String
    let content: Content
    
    init(title: String, icon: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.icon = icon
        self.content = content()
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // 卡片标题与图标
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(.blue)
                
                Text(title)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(.primary)
            }
            .padding(.bottom, 4)
            
            // 卡片内容
            content
        }
        .padding(20)
        .background(Color.white)
        .cornerRadius(16)
        .shadow(color: Color.black.opacity(0.06), radius: 8, x: 0, y: 2)
    }
}

// 专为日期选择设计的字段 - 美化版
struct DatePickerField: View {
    @Binding var date: Date
    
    private var dateFormatter: DateFormatter {
        let formatter = DateFormatter()
        let actualLanguage = LanguageManager.shared.actualLanguage
        formatter.locale = Locale(identifier: actualLanguage.rawValue)
        if actualLanguage == .chinese {
            formatter.dateFormat = "yyyy年M月d日 EEEE"
        } else {
            formatter.dateFormat = "EEEE, MMM d, yyyy"
        }
        return formatter
    }
    
    var body: some View {
        HStack(spacing: 12) {
            // 日历图标容器
            ZStack {
                RoundedRectangle(cornerRadius: 10)
                    .fill(Color.blue.opacity(0.1))
                    .frame(width: 44, height: 44)
                
                Image(systemName: "calendar")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundColor(.blue)
            }
            
            // 日期显示 + 选择器
            DatePicker(
                "",
                selection: $date,
                displayedComponents: .date
            )
            .datePickerStyle(CompactDatePickerStyle())
            .labelsHidden()
            .environment(\.locale, Locale(identifier: LanguageManager.shared.actualLanguage.rawValue))
            
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Color(UIColor.systemGray6).opacity(0.6))
        .cornerRadius(14)
    }
}

// 专为时间选择设计的字段 - 美化版
struct TimeField: View {
    let placeholder: String
    @Binding var time: Date
    var onChange: (() -> Void)? = nil
    
    var localizedPlaceholder: String {
        if placeholder == "开始时间" {
            return "addinterview.start.time".localized
        } else if placeholder == "结束时间" {
            return "addinterview.end.time".localized
        }
        return placeholder
    }
    
    private var timeFormatter: DateFormatter {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter
    }
    
    var body: some View {
        VStack(spacing: 8) {
            // 标签
            Text(localizedPlaceholder)
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(.secondary)
            
            // 时间选择器
            HStack {
                Image(systemName: "clock")
                    .font(.system(size: 14))
                    .foregroundColor(.blue)
                
                DatePicker("", selection: $time, displayedComponents: .hourAndMinute)
                    .datePickerStyle(CompactDatePickerStyle())
                    .labelsHidden()
                    .environment(\.locale, Locale(identifier: LanguageManager.shared.actualLanguage.rawValue))
                    .onChange(of: time) { _ in
                        onChange?()
                    }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(Color(UIColor.systemGray6).opacity(0.6))
            .cornerRadius(12)
        }
        .frame(maxWidth: .infinity)
    }
}

// 卡片视图组件
struct CardView<Content: View>: View {
    let title: String
    let icon: String
    let content: Content
    
    init(title: String, icon: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.icon = icon
        self.content = content()
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // 卡片标题
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundColor(Color(UIColor.systemBlue))
                
                Text(title)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(Color.black)
            }
            
            // 卡片内容
            content
        }
        .padding(20)
        .background(Color.white)
        .cornerRadius(16)
        .shadow(color: Color.black.opacity(0.08), radius: 8, x: 0, y: 2)
    }
}

// 表单字段组件
struct FormField<Content: View>: View {
    let title: String
    let required: Bool
    let content: Content
    
    init(title: String, required: Bool = false, @ViewBuilder content: () -> Content) {
        self.title = title
        self.required = required
        self.content = content()
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 4) {
                Text(title)
                    .font(.system(size: 16, weight: .medium))
                
                if required {
                    Text("*")
                        .foregroundColor(.red)
                        .font(.system(size: 16, weight: .bold))
                }
                
                Spacer()
            }
            
            content
        }
        .padding(.vertical, 6)
    }
}

// 时间选择字段
struct TimePickerField: View {
    let placeholder: String
    @Binding var time: Date
    var onChange: (() -> Void)? = nil
    
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(placeholder)
                .font(.system(size: 14))
                .foregroundColor(.gray)
            
            DatePicker("", selection: $time, displayedComponents: .hourAndMinute)
                .datePickerStyle(CompactDatePickerStyle())
                .labelsHidden()
                .environment(\.locale, Locale(identifier: LanguageManager.shared.actualLanguage.rawValue))
                .onChange(of: time) { _ in
                    onChange?()
                }
                .padding(.vertical, 4)
                .padding(.horizontal, 6)
        }
        .frame(maxWidth: .infinity)
    }
}

// 位置输入字段
struct LocationTextField: View {
    @Binding var text: String
    let placeholder: String
    let keyboardType: UIKeyboardType
    let icon: String
    
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .foregroundColor(Color.gray.opacity(0.7))
                .font(.system(size: 16))
            
            TextField("", text: $text)
                .placeholder(when: text.isEmpty) {
                    Text(placeholder)
                        .foregroundColor(Color.gray.opacity(0.8))
                }
                .font(.system(size: 15))
                .keyboardType(keyboardType)
        }
        .padding(.vertical, 14)
        .padding(.horizontal, 16)
        .background(Color(UIColor.systemGray6))
        .cornerRadius(10)
    }
}

// 选择按钮组件
struct SelectButton: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 15, weight: isSelected ? .semibold : .medium))
                .padding(.vertical, 10)
                .padding(.horizontal, 24)
                .background(
                    RoundedRectangle(cornerRadius: 10)
                        .fill(isSelected ? Color.blue.opacity(0.1) : Color.clear)
                        .overlay(
                            RoundedRectangle(cornerRadius: 10)
                                .stroke(isSelected ? Color.blue : Color.gray.opacity(0.3), lineWidth: 1.5)
                        )
                )
        }
        .buttonStyle(PlainButtonStyle())
        .foregroundColor(isSelected ? .blue : .gray)
    }
}

// 面试类型标签
struct InterviewTypeTag: View {
    let title: String  // rawValue 或自定义类型名称
    let isSelected: Bool
    let action: () -> Void
    
    // 获取显示名称（本地化）
    private var displayTitle: String {
        // 检查是否是预定义类型
        if let type = InterviewType.allCases.first(where: { $0.rawValue == title }) {
            return type.displayName
        }
        // 自定义类型直接显示
        return title
    }
    
    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 14))
                }
                
                Text(displayTitle)
                    .font(.system(size: 14, weight: isSelected ? .semibold : .regular))
            }
            .padding(.vertical, 12)
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(isSelected ? Color.blue.opacity(0.1) : Color.clear)
                    .overlay(
                        RoundedRectangle(cornerRadius: 10)
                            .stroke(isSelected ? Color.blue : Color.gray.opacity(0.3), lineWidth: 1.5)
                    )
            )
        }
        .buttonStyle(PlainButtonStyle())
        .foregroundColor(isSelected ? .blue : .gray)
    }
}

// 操作按钮
struct ActionButton: View {
    let title: String
    let icon: String
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            HStack {
                Image(systemName: icon)
                    .font(.system(size: 17))
                    .foregroundColor(.blue)
                
                Text(title)
                    .font(.system(size: 16))
                    .foregroundColor(.primary)
                
                Spacer()
                
                Image(systemName: "chevron.right")
                    .font(.system(size: 14))
                    .foregroundColor(Color.gray.opacity(0.6))
            }
            .padding(.vertical, 10)
        }
    }
}

// TextField占位符扩展
extension View {
    func placeholder<Content: View>(
        when shouldShow: Bool,
        alignment: Alignment = .leading,
        @ViewBuilder placeholder: () -> Content
    ) -> some View {
        ZStack(alignment: alignment) {
            self
            if shouldShow {
                placeholder()
            }
        }
    }
}

struct AddInterviewView_Previews: PreviewProvider {
    static var previews: some View {
        let dataManager = DataManager()
        let jobId = dataManager.jobs[0].id
        
        return NavigationView {
            AddInterviewView(jobId: jobId)
                .environmentObject(dataManager)
        }
    }
}

private struct AccessibleInterviewDatePicker: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let title: String
    @Binding var selection: Date
    let components: DatePickerComponents
    let identifier: String
    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 8) {
                Text(title).font(.headline)
                DatePicker(title, selection: $selection, displayedComponents: components)
                    .datePickerStyle(.wheel).labelsHidden()
                    .frame(maxWidth: .infinity).clipped()
                    .accessibilityLabel(title).accessibilityIdentifier(identifier)
            }
        } else {
            DatePicker(title, selection: $selection, displayedComponents: components)
                .accessibilityIdentifier(identifier)
        }
    }
}
