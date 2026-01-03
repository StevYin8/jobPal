// ResumeJSON 接口定义
export interface ResumeJSON {
  id: string;
  name: string;
  lastUpdated: number;
  fileType: string;
  fileSize: string;
  filePath?: string;
  fileURL?: string;
  isDefault: boolean;
}

// 简历模型
@Observed
export class Resume {
  id: string;
  name: string;
  lastUpdated: Date;
  fileType: string;
  fileSize: string;
  filePath?: string;
  fileURL?: string;
  isDefault: boolean;

  constructor(
    name: string,
    lastUpdated: Date,
    fileType: string,
    fileSize: string,
    id?: string,
    filePath?: string,
    fileURL?: string,
    isDefault: boolean = false
  ) {
    this.id = id ?? this.generateUUID();
    this.name = name;
    this.lastUpdated = lastUpdated;
    this.fileType = fileType;
    this.fileSize = fileSize;
    this.filePath = filePath;
    this.fileURL = fileURL;
    this.isDefault = isDefault;
  }

  private generateUUID(): string {
    return 'xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx'.replace(/[xy]/g, (c) => {
      const r = Math.random() * 16 | 0;
      const v = c === 'x' ? r : (r & 0x3 | 0x8);
      return v.toString(16);
    });
  }

  // 格式化更新日期
  getFormattedDate(): string {
    const year = this.lastUpdated.getFullYear();
    const month = (this.lastUpdated.getMonth() + 1).toString().padStart(2, '0');
    const day = this.lastUpdated.getDate().toString().padStart(2, '0');
    return `${year}-${month}-${day}`;
  }

  // 转换为JSON对象
  toJSON(): ResumeJSON {
    return {
      id: this.id,
      name: this.name,
      lastUpdated: this.lastUpdated.getTime(),
      fileType: this.fileType,
      fileSize: this.fileSize,
      filePath: this.filePath,
      fileURL: this.fileURL,
      isDefault: this.isDefault
    };
  }

  // 从JSON对象创建
  static fromJSON(json: Record<string, Object>): Resume {
    return new Resume(
      json.name as string,
      new Date(json.lastUpdated as number),
      json.fileType as string,
      json.fileSize as string,
      json.id as string,
      json.filePath as string,
      json.fileURL as string,
      json.isDefault as boolean ?? false
    );
  }
}
