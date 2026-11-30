import SwiftUI

/// Compact date labels can exceed a narrow form at accessibility text sizes.
/// The native wheel keeps every component selectable within the form's width.
struct AccessibleDatePicker: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let title: String
    @Binding var selection: Date
    let components: DatePickerComponents

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                DatePicker(title, selection: $selection, displayedComponents: components)
                    .datePickerStyle(.wheel)
                    .frame(maxWidth: .infinity)
                    .clipped()
            } else {
                DatePicker(title, selection: $selection, displayedComponents: components)
            }
        }
        .labelsHidden()
    }
}
