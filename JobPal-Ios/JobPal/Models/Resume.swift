import Foundation

struct Resume: Identifiable, Codable, Equatable {
    var id = UUID()
    var name: String
    var lastUpdated: Date
    var fileType: String
    var fileSize: String
    var fileURL: URL? // 添加文件URL以便预览
    var isDefault: Bool = false
    
    enum CodingKeys: String, CodingKey {
        case id, name, lastUpdated, fileType, fileSize, fileURLString, isDefault
    }
    
    init(id: UUID, name: String, lastUpdated: Date, fileType: String, fileSize: String, fileURL: URL? = nil, isDefault: Bool = false) {
        self.id = id
        self.name = name
        self.lastUpdated = lastUpdated
        self.fileType = fileType
        self.fileSize = fileSize
        self.fileURL = fileURL
        self.isDefault = isDefault
    }
    
    init(name: String, lastUpdated: Date, fileType: String, fileSize: String, fileURL: URL? = nil, isDefault: Bool = false) {
        self.id = UUID()
        self.name = name
        self.lastUpdated = lastUpdated
        self.fileType = fileType
        self.fileSize = fileSize
        self.fileURL = fileURL
        self.isDefault = isDefault
    }
    
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        lastUpdated = try container.decode(Date.self, forKey: .lastUpdated)
        fileType = try container.decode(String.self, forKey: .fileType)
        fileSize = try container.decode(String.self, forKey: .fileSize)
        isDefault = try container.decodeIfPresent(Bool.self, forKey: .isDefault) ?? false
        
        // 从存储的路径恢复 fileURL
        if let urlString = try container.decodeIfPresent(String.self, forKey: .fileURLString) {
            // 尝试提取文件名（处理旧版本存储的绝对路径）
            let fileName: String
            if let url = URL(string: urlString) {
                fileName = url.lastPathComponent
            } else {
                // 如果不是有效URL，直接使用存储的字符串作为文件名
                fileName = (urlString as NSString).lastPathComponent
            }
            
            // 使用当前 Documents 目录重建完整路径
            if let documentsDirectory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
                fileURL = documentsDirectory.appendingPathComponent(fileName)
            } else {
                fileURL = nil
            }
        } else {
            fileURL = nil
        }
    }
    
    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(name, forKey: .name)
        try container.encode(lastUpdated, forKey: .lastUpdated)
        try container.encode(fileType, forKey: .fileType)
        try container.encode(fileSize, forKey: .fileSize)
        try container.encode(isDefault, forKey: .isDefault)
        // 只存储文件名，而不是完整的绝对路径（因为iOS容器UUID会变化）
        try container.encodeIfPresent(fileURL?.lastPathComponent, forKey: .fileURLString)
    }
} 