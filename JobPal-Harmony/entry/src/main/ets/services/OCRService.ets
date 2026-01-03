import { http } from '@kit.NetworkKit';
import { image } from '@kit.ImageKit';
import { fileIo } from '@kit.CoreFileKit';
import { buffer } from '@kit.ArkTS';

export class OCRService {
  private static instance: OCRService;
  private readonly API_BASE = 'http://120.55.96.42:8000/api';

  private constructor() {}

  static getInstance(): OCRService {
    if (!OCRService.instance) {
      OCRService.instance = new OCRService();
    }
    return OCRService.instance;
  }

  /**
   * 从图片中提取文字
   * @param imagePath 图片文件路径
   * @returns 提取的文字内容
   */
  async extractTextFromImage(imagePath: string): Promise<string> {
    try {
      // 方案1: 使用后端API进行OCR
      const result = await this.extractTextViaAPI(imagePath);
      if (result) {
        return result;
      }

      // 方案2: 如果后端API失败，返回空
      console.error('OCR extraction failed');
      return '';
    } catch (error) {
      console.error('OCR error:', JSON.stringify(error));
      return '';
    }
  }

  /**
   * 从多张图片中提取文字
   * @param imagePaths 图片文件路径数组
   * @returns 合并后的文字内容
   */
  async extractTextFromImages(imagePaths: string[]): Promise<string> {
    const results: string[] = [];

    for (const path of imagePaths) {
      const text = await this.extractTextFromImage(path);
      if (text) {
        results.push(text);
      }
    }

    return results.join('\n\n');
  }

  /**
   * 通过后端API进行OCR识别
   * @param imagePath 图片文件路径
   * @returns 识别的文字
   */
  private async extractTextViaAPI(imagePath: string): Promise<string> {
    try {
      // 读取图片文件
      const imageData = await this.readImageAsBase64(imagePath);
      if (!imageData) {
        return '';
      }

      // 调用后端OCR API
      const httpRequest = http.createHttp();
      const response = await httpRequest.request(
        `${this.API_BASE}/ocr/extract`,
        {
          method: http.RequestMethod.POST,
          header: {
            'Content-Type': 'application/json'
          },
          extraData: JSON.stringify({
            image_base64: imageData
          }),
          connectTimeout: 30000,
          readTimeout: 60000
        }
      );

      httpRequest.destroy();

      if (response.responseCode === 200) {
        const result = JSON.parse(response.result as string) as OCRResult;
        return result.text || '';
      }

      return '';
    } catch (error) {
      console.error('OCR API error:', JSON.stringify(error));
      return '';
    }
  }

  /**
   * 读取图片文件并转换为Base64
   * @param imagePath 图片文件路径
   * @returns Base64编码的图片数据
   */
  private async readImageAsBase64(imagePath: string): Promise<string> {
    try {
      const file = fileIo.openSync(imagePath, fileIo.OpenMode.READ_ONLY);
      const stat = fileIo.statSync(imagePath);
      const arrayBuffer = new ArrayBuffer(stat.size);
      fileIo.readSync(file.fd, arrayBuffer);
      fileIo.closeSync(file);

      // 转换为Base64
      const uint8Array = new Uint8Array(arrayBuffer);
      const base64 = buffer.from(uint8Array).toString('base64');
      return base64;
    } catch (error) {
      console.error('Read image error:', JSON.stringify(error));
      return '';
    }
  }

  /**
   * 从PixelMap提取文字（用于相机/相册选择的图片）
   * @param pixelMap 图片PixelMap对象
   * @returns 提取的文字
   */
  async extractTextFromPixelMap(pixelMap: image.PixelMap): Promise<string> {
    try {
      // 将PixelMap打包为JPEG格式
      const packer = image.createImagePacker();
      const packOpts: image.PackingOption = {
        format: 'image/jpeg',
        quality: 80
      };
      const arrayBuffer = await packer.packing(pixelMap, packOpts);
      packer.release();

      // 转换为Base64
      const uint8Array = new Uint8Array(arrayBuffer);
      const base64 = buffer.from(uint8Array).toString('base64');

      // 调用API
      return await this.extractTextViaBase64(base64);
    } catch (error) {
      console.error('Extract from PixelMap error:', JSON.stringify(error));
      return '';
    }
  }

  /**
   * 通过Base64图片数据调用OCR API
   * @param base64Data Base64编码的图片数据
   * @returns 识别的文字
   */
  private async extractTextViaBase64(base64Data: string): Promise<string> {
    try {
      const httpRequest = http.createHttp();
      const response = await httpRequest.request(
        `${this.API_BASE}/ocr/extract`,
        {
          method: http.RequestMethod.POST,
          header: {
            'Content-Type': 'application/json'
          },
          extraData: JSON.stringify({
            image_base64: base64Data
          }),
          connectTimeout: 30000,
          readTimeout: 60000
        }
      );

      httpRequest.destroy();

      if (response.responseCode === 200) {
        const result = JSON.parse(response.result as string) as OCRResult;
        return result.text || '';
      }

      return '';
    } catch (error) {
      console.error('OCR API error:', JSON.stringify(error));
      return '';
    }
  }
}

interface OCRResult {
  success: boolean;
  text: string;
  confidence?: number;
}

// 导出单例
export const ocrService = OCRService.getInstance();
