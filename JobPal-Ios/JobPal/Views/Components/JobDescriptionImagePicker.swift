//
//  JobDescriptionImagePicker.swift
//  JobPal
//
//  职位描述图片选择器组件
//

import SwiftUI
import PhotosUI

// MARK: - 可拖拽排序的图片网格
struct DraggableImageGrid: View {
    @Binding var images: [UIImage]
    @Binding var imagePaths: [String]
    let onDelete: (Int) -> Void
    let onAddMore: () -> Void
    let maxImages: Int
    
    @State private var draggedItem: Int?
    
    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]
    
    var body: some View {
        LazyVGrid(columns: columns, spacing: 12) {
            ForEach(Array(images.enumerated()), id: \.offset) { index, image in
                ZStack(alignment: .topTrailing) {
                    Image(uiImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: 100, height: 100)
                        .clipped()
                        .cornerRadius(8)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .stroke(draggedItem == index ? Color.blue : Color.clear, lineWidth: 2)
                        )
                    
                    // 删除按钮
                    Button(action: {
                        onDelete(index)
                    }) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 20))
                            .foregroundColor(.white)
                            .background(Circle().fill(Color.black.opacity(0.6)))
                    }
                    .offset(x: 6, y: -6)
                    
                    // 序号标签
                    Text("\(index + 1)")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 20, height: 20)
                        .background(Color.blue)
                        .cornerRadius(10)
                        .offset(x: -6, y: -6)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
                .onDrag {
                    self.draggedItem = index
                    return NSItemProvider(object: String(index) as NSString)
                }
                .onDrop(of: [.text], delegate: ImageDropDelegate(
                    item: index,
                    images: $images,
                    imagePaths: $imagePaths,
                    draggedItem: $draggedItem
                ))
            }
            
            // 添加更多图片按钮
            if images.count < maxImages {
                Button(action: onAddMore) {
                    VStack(spacing: 8) {
                        Image(systemName: "plus")
                            .font(.system(size: 24))
                            .foregroundColor(Color.secondaryText)
                        
                        Text("addjob.description.add.image".localized)
                            .font(.system(size: 12))
                            .foregroundColor(Color.secondaryText)
                    }
                    .frame(width: 100, height: 100)
                    .background(Color.tertiaryBackground)
                    .cornerRadius(8)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(style: StrokeStyle(lineWidth: 1, dash: [5]))
                            .foregroundColor(Color.secondaryText.opacity(0.5))
                    )
                }
            }
        }
    }
}

// MARK: - 拖放代理
struct ImageDropDelegate: DropDelegate {
    let item: Int
    @Binding var images: [UIImage]
    @Binding var imagePaths: [String]
    @Binding var draggedItem: Int?
    
    func performDrop(info: DropInfo) -> Bool {
        draggedItem = nil
        return true
    }
    
    func dropEntered(info: DropInfo) {
        guard let draggedItem = draggedItem, draggedItem != item else { return }
        
        withAnimation(.default) {
            let fromIndex = draggedItem
            let toIndex = item
            
            // 交换图片
            images.swapAt(fromIndex, toIndex)
            
            // 同时交换路径（如果存在）
            if imagePaths.count > max(fromIndex, toIndex) {
                imagePaths.swapAt(fromIndex, toIndex)
            }
            
            self.draggedItem = toIndex
        }
    }
    
    func dropUpdated(info: DropInfo) -> DropProposal? {
        return DropProposal(operation: .move)
    }
}

// MARK: - 职位描述图片编辑器
struct JobDescriptionImageEditor: View {
    @Binding var descriptionType: DescriptionType
    @Binding var descriptionText: String
    @Binding var descriptionImages: [UIImage]
    @Binding var descriptionImagePaths: [String]
    
    @State private var selectedItems: [PhotosPickerItem] = []
    @State private var isLoadingImages = false
    
    let maxImages = 5
    
    private var remainingSlots: Int {
        max(0, maxImages - descriptionImages.count)
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // 类型选择器
            HStack(spacing: 0) {
                Button(action: {
                    withAnimation {
                        descriptionType = .text
                    }
                }) {
                    HStack(spacing: 6) {
                        Image(systemName: "text.alignleft")
                            .font(.system(size: 14))
                        Text("addjob.description.type.text".localized)
                            .font(.system(size: 14, weight: .medium))
                    }
                    .foregroundColor(descriptionType == .text ? .white : Color.primaryText)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(descriptionType == .text ? Color.primaryAccent : Color.clear)
                    .cornerRadius(8)
                }
                
                Button(action: {
                    withAnimation {
                        descriptionType = .images
                    }
                }) {
                    HStack(spacing: 6) {
                        Image(systemName: "photo.on.rectangle")
                            .font(.system(size: 14))
                        Text("addjob.description.type.images".localized)
                            .font(.system(size: 14, weight: .medium))
                    }
                    .foregroundColor(descriptionType == .images ? .white : Color.primaryText)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(descriptionType == .images ? Color.primaryAccent : Color.clear)
                    .cornerRadius(8)
                }
            }
            .padding(4)
            .background(Color.tertiaryBackground)
            .cornerRadius(10)
            
            // 内容区域
            if descriptionType == .text {
                TextEditor(text: $descriptionText)
                    .frame(height: 120)
                    .padding(.vertical, 8)
                    .padding(.horizontal, 12)
                    .background(Color.tertiaryBackground)
                    .cornerRadius(10)
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    if descriptionImages.isEmpty {
                        // 空状态 - 使用 PhotosPicker
                        PhotosPicker(
                            selection: $selectedItems,
                            maxSelectionCount: maxImages,
                            matching: .images
                        ) {
                            VStack(spacing: 12) {
                                if isLoadingImages {
                                    ProgressView()
                                        .scaleEffect(1.5)
                                } else {
                                    Image(systemName: "photo.badge.plus")
                                        .font(.system(size: 32))
                                        .foregroundColor(Color.secondaryText)
                                }
                                
                                Text("addjob.description.select.images".localized)
                                    .font(.system(size: 14))
                                    .foregroundColor(Color.secondaryText)
                                
                                Text("addjob.description.max.images".localized(with: String(maxImages)))
                                    .font(.system(size: 12))
                                    .foregroundColor(Color.secondaryText.opacity(0.7))
                            }
                            .frame(maxWidth: .infinity)
                            .frame(height: 150)
                            .background(Color.tertiaryBackground)
                            .cornerRadius(10)
                            .overlay(
                                RoundedRectangle(cornerRadius: 10)
                                    .stroke(style: StrokeStyle(lineWidth: 1, dash: [8]))
                                    .foregroundColor(Color.secondaryText.opacity(0.5))
                            )
                        }
                    } else {
                        // 图片网格 - 使用内联的 PhotosPicker
                        DraggableImageGridWithPicker(
                            images: $descriptionImages,
                            imagePaths: $descriptionImagePaths,
                            selectedItems: $selectedItems,
                            isLoadingImages: $isLoadingImages,
                            maxImages: maxImages
                        )
                        
                        // 提示文字
                        Text("addjob.description.drag.hint".localized)
                            .font(.system(size: 12))
                            .foregroundColor(Color.secondaryText)
                            .padding(.top, 4)
                    }
                }
            }
        }
        .onChange(of: selectedItems) { newItems in
            loadImages(from: newItems)
        }
    }
    
    private func loadImages(from items: [PhotosPickerItem]) {
        guard !items.isEmpty else { return }
        
        isLoadingImages = true
        
        Task {
            var newImages: [UIImage] = []
            
            for item in items {
                if let data = try? await item.loadTransferable(type: Data.self),
                   let image = UIImage(data: data) {
                    newImages.append(image)
                }
            }
            
            await MainActor.run {
                descriptionImages.append(contentsOf: newImages)
                selectedItems.removeAll()
                isLoadingImages = false
            }
        }
    }
}

// MARK: - 带 PhotosPicker 的可拖拽图片网格
struct DraggableImageGridWithPicker: View {
    @Binding var images: [UIImage]
    @Binding var imagePaths: [String]
    @Binding var selectedItems: [PhotosPickerItem]
    @Binding var isLoadingImages: Bool
    let maxImages: Int
    
    @State private var draggedItem: Int?
    
    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]
    
    private var remainingSlots: Int {
        max(1, maxImages - images.count)
    }
    
    var body: some View {
        LazyVGrid(columns: columns, spacing: 12) {
            ForEach(Array(images.enumerated()), id: \.offset) { index, image in
                ZStack(alignment: .topTrailing) {
                    Image(uiImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: 100, height: 100)
                        .clipped()
                        .cornerRadius(8)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .stroke(draggedItem == index ? Color.blue : Color.clear, lineWidth: 2)
                        )
                    
                    // 删除按钮
                    Button(action: {
                        withAnimation {
                            images.remove(at: index)
                            if imagePaths.count > index {
                                imagePaths.remove(at: index)
                            }
                        }
                    }) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 20))
                            .foregroundColor(.white)
                            .background(Circle().fill(Color.black.opacity(0.6)))
                    }
                    .offset(x: 6, y: -6)
                    
                    // 序号标签
                    Text("\(index + 1)")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 20, height: 20)
                        .background(Color.blue)
                        .cornerRadius(10)
                        .offset(x: -6, y: -6)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
                .onDrag {
                    self.draggedItem = index
                    return NSItemProvider(object: String(index) as NSString)
                }
                .onDrop(of: [.text], delegate: ImageDropDelegate(
                    item: index,
                    images: $images,
                    imagePaths: $imagePaths,
                    draggedItem: $draggedItem
                ))
            }
            
            // 添加更多图片按钮
            if images.count < maxImages {
                PhotosPicker(
                    selection: $selectedItems,
                    maxSelectionCount: remainingSlots,
                    matching: .images
                ) {
                    VStack(spacing: 8) {
                        if isLoadingImages {
                            ProgressView()
                        } else {
                            Image(systemName: "plus")
                                .font(.system(size: 24))
                                .foregroundColor(Color.secondaryText)
                        }
                        
                        Text("addjob.description.add.image".localized)
                            .font(.system(size: 12))
                            .foregroundColor(Color.secondaryText)
                    }
                    .frame(width: 100, height: 100)
                    .background(Color.tertiaryBackground)
                    .cornerRadius(8)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(style: StrokeStyle(lineWidth: 1, dash: [5]))
                            .foregroundColor(Color.secondaryText.opacity(0.5))
                    )
                }
            }
        }
    }
}

// MARK: - 图片存储管理器
class JobDescriptionImageManager {
    static let shared = JobDescriptionImageManager()
    
    private let fileManager = FileManager.default
    private var documentsDirectory: URL {
        fileManager.urls(for: .documentDirectory, in: .userDomainMask).first!
    }
    
    private var jobImagesDirectory: URL {
        documentsDirectory.appendingPathComponent("JobDescriptionImages", isDirectory: true)
    }
    
    private init() {
        createDirectoryIfNeeded()
    }
    
    private func createDirectoryIfNeeded() {
        if !fileManager.fileExists(atPath: jobImagesDirectory.path) {
            try? fileManager.createDirectory(at: jobImagesDirectory, withIntermediateDirectories: true)
        }
    }
    
    // 保存图片并返回路径
    func saveImages(_ images: [UIImage], forJobId jobId: UUID) -> [String] {
        var paths: [String] = []
        
        for (index, image) in images.enumerated() {
            let fileName = "\(jobId.uuidString)_\(index)_\(Date().timeIntervalSince1970).jpg"
            let filePath = jobImagesDirectory.appendingPathComponent(fileName)
            
            if let data = image.jpegData(compressionQuality: 0.8) {
                do {
                    try data.write(to: filePath)
                    paths.append(fileName)
                } catch {
                    print("保存图片失败: \(error)")
                }
            }
        }
        
        return paths
    }
    
    // 加载图片
    func loadImages(fromPaths paths: [String]) -> [UIImage] {
        var images: [UIImage] = []
        
        print("📷 尝试加载 \(paths.count) 张图片")
        print("📷 图片目录: \(jobImagesDirectory.path)")
        
        for path in paths {
            let filePath = jobImagesDirectory.appendingPathComponent(path)
            let exists = fileManager.fileExists(atPath: filePath.path)
            print("📷 图片路径: \(filePath.path), 存在: \(exists)")
            
            if let data = try? Data(contentsOf: filePath),
               let image = UIImage(data: data) {
                images.append(image)
                print("📷 ✅ 成功加载图片: \(path)")
            } else {
                print("📷 ❌ 加载失败: \(path)")
            }
        }
        
        print("📷 总共加载成功: \(images.count) 张")
        return images
    }
    
    // 删除图片
    func deleteImages(atPaths paths: [String]) {
        for path in paths {
            let filePath = jobImagesDirectory.appendingPathComponent(path)
            try? fileManager.removeItem(at: filePath)
        }
    }
    
    // 获取图片完整路径
    func getFullPath(for fileName: String) -> URL {
        return jobImagesDirectory.appendingPathComponent(fileName)
    }
}

// MARK: - 职位描述图片展示视图（用于详情页）
struct JobDescriptionImagesView: View {
    let imagePaths: [String]
    @State private var selectedImageIndex: Int? = nil
    @State private var loadedImages: [UIImage] = []
    @State private var isLoading = true
    
    private let columns = [
        GridItem(.flexible(), spacing: 8),
        GridItem(.flexible(), spacing: 8),
        GridItem(.flexible(), spacing: 8)
    ]
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if isLoading {
                // 加载中状态
                HStack {
                    Spacer()
                    ProgressView()
                        .padding()
                    Spacer()
                }
            } else if loadedImages.isEmpty {
                // 加载失败或图片不存在
                HStack {
                    Spacer()
                    VStack(spacing: 8) {
                        Image(systemName: "photo.badge.exclamationmark")
                            .font(.system(size: 32))
                            .foregroundColor(Color.secondaryText)
                        Text("图片无法加载")
                            .font(.system(size: 14))
                            .foregroundColor(Color.secondaryText)
                    }
                    .padding()
                    Spacer()
                }
            } else {
                LazyVGrid(columns: columns, spacing: 8) {
                    ForEach(Array(loadedImages.enumerated()), id: \.offset) { index, image in
                        Button(action: {
                            selectedImageIndex = index
                        }) {
                            Image(uiImage: image)
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                                .frame(width: 100, height: 100)
                                .clipped()
                                .cornerRadius(8)
                        }
                    }
                }
            }
        }
        .onAppear {
            loadImages()
        }
        .fullScreenCover(item: Binding(
            get: { selectedImageIndex.map { ImageViewerItem(index: $0) } },
            set: { selectedImageIndex = $0?.index }
        )) { item in
            ImageViewerView(images: loadedImages, selectedIndex: item.index)
        }
    }
    
    private func loadImages() {
        isLoading = true
        loadedImages = JobDescriptionImageManager.shared.loadImages(fromPaths: imagePaths)
        isLoading = false
    }
}

// 用于fullScreenCover的包装类型
struct ImageViewerItem: Identifiable {
    let id = UUID()
    let index: Int
}

// MARK: - 全屏图片查看器
struct ImageViewerView: View {
    let images: [UIImage]
    let selectedIndex: Int
    @Environment(\.presentationMode) var presentationMode
    @State private var currentIndex: Int
    
    init(images: [UIImage], selectedIndex: Int) {
        self.images = images
        self.selectedIndex = selectedIndex
        _currentIndex = State(initialValue: selectedIndex)
    }
    
    var body: some View {
        ZStack {
            Color.black.edgesIgnoringSafeArea(.all)
            
            // 使用简单的TabView实现左右滑动
            TabView(selection: $currentIndex) {
                ForEach(Array(images.enumerated()), id: \.offset) { index, image in
                    ZoomableImageView(image: image) {
                        // 点击图片关闭
                        presentationMode.wrappedValue.dismiss()
                    }
                    .tag(index)
                }
            }
            .tabViewStyle(PageTabViewStyle(indexDisplayMode: .never))
            
            // 顶部关闭按钮和底部页码
            VStack {
                HStack {
                    Spacer()
                    Button(action: {
                        presentationMode.wrappedValue.dismiss()
                    }) {
                        ZStack {
                            Circle()
                                .fill(Color.black.opacity(0.5))
                                .frame(width: 36, height: 36)
                            Image(systemName: "xmark")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundColor(.white)
                        }
                    }
                    .padding(.top, 50)
                    .padding(.trailing, 20)
                }
                Spacer()
                
                // 页码指示器
                if images.count > 1 {
                    HStack(spacing: 6) {
                        ForEach(0..<images.count, id: \.self) { index in
                            Circle()
                                .fill(index == currentIndex ? Color.white : Color.white.opacity(0.4))
                                .frame(width: 8, height: 8)
                        }
                    }
                    .padding(.vertical, 8)
                    .padding(.horizontal, 16)
                    .background(Color.black.opacity(0.4))
                    .cornerRadius(20)
                    .padding(.bottom, 50)
                }
            }
        }
        .statusBar(hidden: true)
    }
}

// MARK: - 可缩放的图片视图
struct ZoomableImageView: View {
    let image: UIImage
    let onTap: () -> Void
    
    @State private var scale: CGFloat = 1.0
    @State private var lastScale: CGFloat = 1.0
    @State private var offset: CGSize = .zero
    @State private var lastOffset: CGSize = .zero
    @GestureState private var isDragging = false
    
    init(image: UIImage, onTap: @escaping () -> Void = {}) {
        self.image = image
        self.onTap = onTap
    }
    
    var body: some View {
        GeometryReader { geometry in
            Image(uiImage: image)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .scaleEffect(scale)
                .offset(offset)
                .gesture(
                    MagnificationGesture()
                        .onChanged { value in
                            let delta = value / lastScale
                            lastScale = value
                            scale = min(max(scale * delta, 1), 4)
                        }
                        .onEnded { _ in
                            lastScale = 1.0
                            if scale < 1 {
                                withAnimation {
                                    scale = 1
                                    offset = .zero
                                }
                            }
                        }
                )
                // 只在放大时才启用拖动手势，避免与TabView滑动冲突
                .gesture(
                    scale > 1 ?
                    DragGesture()
                        .updating($isDragging) { _, state, _ in
                            state = true
                        }
                        .onChanged { value in
                            offset = CGSize(
                                width: lastOffset.width + value.translation.width,
                                height: lastOffset.height + value.translation.height
                            )
                        }
                        .onEnded { _ in
                            lastOffset = offset
                        }
                    : nil
                )
                .onTapGesture(count: 2) {
                    withAnimation {
                        if scale > 1 {
                            scale = 1
                            offset = .zero
                            lastOffset = .zero
                        } else {
                            scale = 2
                        }
                    }
                }
                .onTapGesture(count: 1) {
                    // 单击关闭（仅在未缩放时）
                    if scale == 1 {
                        onTap()
                    }
                }
                .frame(width: geometry.size.width, height: geometry.size.height)
        }
    }
}
