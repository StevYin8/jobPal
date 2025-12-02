import Foundation
import Vision
import UIKit

/// 图片文字提取工具 (OCR)
class ImageTextExtractor {
    static let shared = ImageTextExtractor()
    
    private init() {}
    
    /// 从图片路径提取文字
    /// - Parameter imagePath: 图片文件相对路径
    /// - Returns: 提取的文字内容
    func extractText(from imagePath: String) -> String? {
        // 获取完整的文件路径
        guard let fullPath = getFullPath(for: imagePath) else {
            print("⚠️ ImageTextExtractor: Invalid image path: \(imagePath)")
            return nil
        }
        
        guard let image = UIImage(contentsOfFile: fullPath) else {
            print("⚠️ ImageTextExtractor: Failed to load image from: \(fullPath)")
            return nil
        }
        
        return extractText(from: image)
    }
    
    /// 从多张图片路径提取文字
    /// - Parameter imagePaths: 图片文件路径数组
    /// - Returns: 合并后的文字内容
    func extractText(from imagePaths: [String]) -> String? {
        var allTexts: [String] = []
        
        for path in imagePaths {
            if let text = extractText(from: path), !text.isEmpty {
                allTexts.append(text)
            }
        }
        
        return allTexts.isEmpty ? nil : allTexts.joined(separator: "\n\n")
    }
    
    /// 从 UIImage 提取文字
    /// - Parameter image: UIImage 对象
    /// - Returns: 提取的文字内容
    func extractText(from image: UIImage) -> String? {
        guard let cgImage = image.cgImage else {
            print("⚠️ ImageTextExtractor: Failed to get CGImage")
            return nil
        }
        
        var recognizedText = ""
        let semaphore = DispatchSemaphore(value: 0)
        
        // 创建文字识别请求
        let request = VNRecognizeTextRequest { request, error in
            defer { semaphore.signal() }
            
            if let error = error {
                print("⚠️ ImageTextExtractor: Recognition error: \(error.localizedDescription)")
                return
            }
            
            guard let observations = request.results as? [VNRecognizedTextObservation] else {
                print("⚠️ ImageTextExtractor: No observations found")
                return
            }
            
            // 按垂直位置排序，确保文字顺序正确
            let sortedObservations = observations.sorted { $0.boundingBox.maxY > $1.boundingBox.maxY }
            
            var lines: [String] = []
            for observation in sortedObservations {
                if let candidate = observation.topCandidates(1).first {
                    lines.append(candidate.string)
                }
            }
            
            recognizedText = lines.joined(separator: "\n")
        }
        
        // 配置识别参数
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["zh-Hans", "zh-Hant", "en-US"] // 支持中文和英文
        request.usesLanguageCorrection = true
        
        // 执行请求
        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        
        do {
            try handler.perform([request])
            _ = semaphore.wait(timeout: .now() + 30) // 最多等待30秒
        } catch {
            print("⚠️ ImageTextExtractor: Handler error: \(error.localizedDescription)")
            return nil
        }
        
        return recognizedText.isEmpty ? nil : recognizedText
    }
    
    /// 异步从图片提取文字
    /// - Parameter image: UIImage 对象
    /// - Returns: 提取的文字内容
    func extractTextAsync(from image: UIImage) async -> String? {
        guard let cgImage = image.cgImage else {
            print("⚠️ ImageTextExtractor: Failed to get CGImage")
            return nil
        }
        
        return await withCheckedContinuation { continuation in
            let request = VNRecognizeTextRequest { request, error in
                if let error = error {
                    print("⚠️ ImageTextExtractor: Recognition error: \(error.localizedDescription)")
                    continuation.resume(returning: nil)
                    return
                }
                
                guard let observations = request.results as? [VNRecognizedTextObservation] else {
                    continuation.resume(returning: nil)
                    return
                }
                
                // 按垂直位置排序
                let sortedObservations = observations.sorted { $0.boundingBox.maxY > $1.boundingBox.maxY }
                
                var lines: [String] = []
                for observation in sortedObservations {
                    if let candidate = observation.topCandidates(1).first {
                        lines.append(candidate.string)
                    }
                }
                
                let text = lines.joined(separator: "\n")
                continuation.resume(returning: text.isEmpty ? nil : text)
            }
            
            request.recognitionLevel = .accurate
            request.recognitionLanguages = ["zh-Hans", "zh-Hant", "en-US"]
            request.usesLanguageCorrection = true
            
            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            
            do {
                try handler.perform([request])
            } catch {
                print("⚠️ ImageTextExtractor: Handler error: \(error.localizedDescription)")
                continuation.resume(returning: nil)
            }
        }
    }
    
    /// 异步从多张图片路径提取文字
    /// - Parameter imagePaths: 图片文件路径数组
    /// - Returns: 合并后的文字内容
    func extractTextAsync(from imagePaths: [String]) async -> String? {
        var allTexts: [String] = []
        
        for path in imagePaths {
            guard let fullPath = getFullPath(for: path),
                  let image = UIImage(contentsOfFile: fullPath) else {
                continue
            }
            
            if let text = await extractTextAsync(from: image), !text.isEmpty {
                allTexts.append(text)
            }
        }
        
        return allTexts.isEmpty ? nil : allTexts.joined(separator: "\n\n")
    }
    
    // MARK: - Private Helpers
    
    private func getFullPath(for relativePath: String) -> String? {
        let fileManager = FileManager.default
        guard let documentsURL = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first else {
            return nil
        }
        
        let fullPath = documentsURL.appendingPathComponent(relativePath).path
        
        if fileManager.fileExists(atPath: fullPath) {
            return fullPath
        }
        
        // 也尝试直接使用路径
        if fileManager.fileExists(atPath: relativePath) {
            return relativePath
        }
        
        return nil
    }
}
