//
//  JobFilterSheet.swift
//  JobPal
//
//  职位筛选面板
//

import SwiftUI

struct JobFilterSheet: View {
    @ObservedObject var viewModel: JobExploreViewModel
    @Environment(\.dismiss) private var dismiss
    
    // 本地筛选状态（用于预览，点击确定后才应用）
    @State private var selectedCity: String?
    @State private var selectedSource: String?
    @State private var salaryMin: Int?
    @State private var salaryMax: Int?
    @State private var isRemote: Bool?
    @State private var selectedDays: Int = 30
    
    // 薪资选项
    private let salaryOptions = [
        (nil, "不限"),
        (5000, "5K"),
        (10000, "10K"),
        (15000, "15K"),
        (20000, "20K"),
        (25000, "25K"),
        (30000, "30K"),
        (40000, "40K"),
        (50000, "50K+")
    ]
    
    // 时间范围选项
    private let daysOptions = [
        (7, "最近7天"),
        (15, "最近15天"),
        (30, "最近30天"),
        (60, "最近60天"),
        (90, "最近90天")
    ]
    
    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    // 城市筛选
                    filterSection(title: "explore.filter.city".localized) {
                        citySelector
                    }
                    
                    // 来源筛选
                    filterSection(title: "explore.filter.source".localized) {
                        sourceSelector
                    }
                    
                    // 薪资范围
                    filterSection(title: "explore.filter.salary".localized) {
                        salarySelector
                    }
                    
                    // 工作类型
                    filterSection(title: "explore.filter.type".localized) {
                        workTypeSelector
                    }
                    
                    // 发布时间
                    filterSection(title: "explore.filter.time".localized) {
                        timeSelector
                    }
                }
                .padding(20)
            }
            .background(Color.background)
            .navigationTitle("explore.filter.title".localized)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("common.cancel".localized) {
                        dismiss()
                    }
                    .foregroundColor(Color.secondaryText)
                }
                
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("explore.filter.reset".localized) {
                        resetFilters()
                    }
                    .foregroundColor(Color.primaryAccent)
                }
            }
            .safeAreaInset(edge: .bottom) {
                applyButton
            }
        }
        .onAppear {
            loadCurrentFilters()
        }
    }
    
    // MARK: - 筛选区块
    private func filterSection<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(Color.primaryText)
            
            content()
        }
    }
    
    // MARK: - 城市选择器
    private var citySelector: some View {
        FlowLayout(spacing: 8) {
            // 不限选项
            FilterChip(
                title: "不限",
                isSelected: selectedCity == nil
            ) {
                selectedCity = nil
            }
            
            // 热门城市
            ForEach(viewModel.availableCities.prefix(12), id: \.self) { city in
                FilterChip(
                    title: city,
                    isSelected: selectedCity == city
                ) {
                    selectedCity = city
                }
            }
        }
    }
    
    // MARK: - 来源选择器
    private var sourceSelector: some View {
        FlowLayout(spacing: 8) {
            FilterChip(
                title: "不限",
                isSelected: selectedSource == nil
            ) {
                selectedSource = nil
            }
            
            ForEach(viewModel.availableSources, id: \.self) { source in
                FilterChip(
                    title: sourceDisplayName(source),
                    isSelected: selectedSource == source
                ) {
                    selectedSource = source
                }
            }
        }
    }
    
    // MARK: - 薪资选择器
    private var salarySelector: some View {
        VStack(spacing: 12) {
            // 最低薪资
            HStack {
                Text("最低")
                    .font(.system(size: 14))
                    .foregroundColor(Color.secondaryText)
                    .frame(width: 40)
                
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(salaryOptions, id: \.1) { option in
                            FilterChip(
                                title: option.1,
                                isSelected: salaryMin == option.0
                            ) {
                                salaryMin = option.0
                            }
                        }
                    }
                }
            }
            
            // 最高薪资
            HStack {
                Text("最高")
                    .font(.system(size: 14))
                    .foregroundColor(Color.secondaryText)
                    .frame(width: 40)
                
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(salaryOptions, id: \.1) { option in
                            FilterChip(
                                title: option.1,
                                isSelected: salaryMax == option.0
                            ) {
                                salaryMax = option.0
                            }
                        }
                    }
                }
            }
        }
    }
    
    // MARK: - 工作类型选择器
    private var workTypeSelector: some View {
        FlowLayout(spacing: 8) {
            FilterChip(
                title: "不限",
                isSelected: isRemote == nil
            ) {
                isRemote = nil
            }
            
            FilterChip(
                title: "远程办公",
                icon: "house.fill",
                isSelected: isRemote == true
            ) {
                isRemote = true
            }
            
            FilterChip(
                title: "坐班",
                icon: "building.2.fill",
                isSelected: isRemote == false
            ) {
                isRemote = false
            }
        }
    }
    
    // MARK: - 时间选择器
    private var timeSelector: some View {
        FlowLayout(spacing: 8) {
            ForEach(daysOptions, id: \.0) { option in
                FilterChip(
                    title: option.1,
                    isSelected: selectedDays == option.0
                ) {
                    selectedDays = option.0
                }
            }
        }
    }
    
    // MARK: - 应用按钮
    private var applyButton: some View {
        Button(action: applyFilters) {
            Text("explore.filter.apply".localized)
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 50)
                .background(Color.primaryAccent)
                .cornerRadius(12)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(Color.secondaryBackground)
    }
    
    // MARK: - Helper Methods
    
    private func loadCurrentFilters() {
        selectedCity = viewModel.filter.city
        selectedSource = viewModel.filter.source
        salaryMin = viewModel.filter.salaryMin
        salaryMax = viewModel.filter.salaryMax
        isRemote = viewModel.filter.isRemote
        selectedDays = viewModel.filter.days
    }
    
    private func resetFilters() {
        selectedCity = nil
        selectedSource = nil
        salaryMin = nil
        salaryMax = nil
        isRemote = nil
        selectedDays = 30
    }
    
    private func applyFilters() {
        viewModel.filter.city = selectedCity
        viewModel.filter.source = selectedSource
        viewModel.filter.salaryMin = salaryMin
        viewModel.filter.salaryMax = salaryMax
        viewModel.filter.isRemote = isRemote
        viewModel.filter.days = selectedDays
        viewModel.applyFilter()
        dismiss()
    }
    
    private func sourceDisplayName(_ source: String) -> String {
        switch source.lowercased() {
        case "eleduck": return "Eleduck"
        case "v2ex": return "V2EX"
        case "boss": return "Boss直聘"
        case "lagou": return "拉勾"
        case "zhipin": return "智联"
        case "liepin": return "猎聘"
        default: return source.capitalized
        }
    }
}

// MARK: - 筛选芯片组件
struct FilterChip: View {
    let title: String
    var icon: String? = nil
    let isSelected: Bool
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if let icon = icon {
                    Image(systemName: icon)
                        .font(.system(size: 12))
                }
                Text(title)
                    .font(.system(size: 13))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(isSelected ? Color.primaryAccent : Color.secondaryBackground)
            .foregroundColor(isSelected ? .white : Color.primaryText)
            .cornerRadius(8)
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(isSelected ? Color.clear : Color.divider, lineWidth: 1)
            )
        }
    }
}

// MARK: - Preview
struct JobFilterSheet_Previews: PreviewProvider {
    static var previews: some View {
        JobFilterSheet(viewModel: JobExploreViewModel())
    }
}
