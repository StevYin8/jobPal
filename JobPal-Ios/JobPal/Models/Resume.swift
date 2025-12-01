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
        if let urlString = try container.decodeIfPresent(String.self, forKey: .fileURLString),
           let url = URL(string: urlString) {
            fileURL = url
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
        try container.encodeIfPresent(fileURL?.absoluteString, forKey: .fileURLString)
    }
} 