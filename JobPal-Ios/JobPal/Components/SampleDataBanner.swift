//
//  SampleDataBanner.swift
//  JobPal
//
//  示例数据提示横幅
//

import SwiftUI

struct SampleDataBanner: View {
    let onClear: () -> Void
    
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "info.circle.fill")
                .font(.system(size: 16))
                .foregroundColor(Color(hex: "FF9500"))
            
            Text("sample.data.banner.text".localized)
                .font(.system(size: 14))
                .foregroundColor(Color.primaryText)
            
            Spacer()
            
            Button(action: onClear) {
                Text("sample.data.banner.clear".localized)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(Color(hex: "007AFF"))
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Color(hex: "FF9500").opacity(0.15))
        .cornerRadius(8)
        .padding(.horizontal, 16)
    }
}

#Preview {
    VStack {
        SampleDataBanner(onClear: {})
        Spacer()
    }
    .background(Color.background)
}
