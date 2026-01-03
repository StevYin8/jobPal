import { fileIo } from '@kit.CoreFileKit';
import { common } from '@kit.AbilityKit';
import { buffer } from '@kit.ArkTS';

export class PDFExportService {
  private static instance: PDFExportService;

  private constructor() {}

  static getInstance(): PDFExportService {
    if (!PDFExportService.instance) {
      PDFExportService.instance = new PDFExportService();
    }
    return PDFExportService.instance;
  }

  /**
   * 导出Markdown内容为PDF（通过HTML中间格式）
   * 由于鸿蒙原生PDF生成能力有限，使用HTML转PDF的方式
   * @param content Markdown或纯文本内容
   * @param title 文档标题
   * @returns 导出的文件路径
   */
  async exportToPDF(content: string, title: string = 'AI生成内容'): Promise<string | null> {
    try {
      const context = getContext() as common.UIAbilityContext;
      const filesDir = context.filesDir;

      // 生成HTML内容
      const htmlContent = this.convertToHTML(content, title);

      // 保存为HTML文件（可以用WebView打印为PDF）
      const timestamp = new Date().getTime();
      const fileName = `${title.replace(/[^a-zA-Z0-9\u4e00-\u9fa5]/g, '_')}_${timestamp}.html`;
      const filePath = `${filesDir}/${fileName}`;

      const file = fileIo.openSync(filePath, fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY);
      const uint8Array = new TextEncoder().encode(htmlContent);
      fileIo.writeSync(file.fd, uint8Array.buffer);
      fileIo.closeSync(file);

      console.info(`PDF/HTML exported to: ${filePath}`);
      return filePath;
    } catch (error) {
      console.error('Export to PDF error:', JSON.stringify(error));
      return null;
    }
  }

  /**
   * 导出AI聊天记录
   * @param messages 聊天消息数组
   * @param title 标题
   * @returns 导出的文件路径
   */
  async exportChatToPDF(messages: ChatExportMessage[], title: string = 'AI对话记录'): Promise<string | null> {
    try {
      const context = getContext() as common.UIAbilityContext;
      const filesDir = context.filesDir;

      // 生成聊天记录HTML
      const htmlContent = this.convertChatToHTML(messages, title);

      const timestamp = new Date().getTime();
      const fileName = `chat_${timestamp}.html`;
      const filePath = `${filesDir}/${fileName}`;

      const file = fileIo.openSync(filePath, fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY);
      const uint8Array = new TextEncoder().encode(htmlContent);
      fileIo.writeSync(file.fd, uint8Array.buffer);
      fileIo.closeSync(file);

      console.info(`Chat exported to: ${filePath}`);
      return filePath;
    } catch (error) {
      console.error('Export chat error:', JSON.stringify(error));
      return null;
    }
  }

  /**
   * 将Markdown转换为HTML
   */
  private convertToHTML(content: string, title: string): string {
    // 简单的Markdown到HTML转换
    let htmlBody = content
      // 标题
      .replace(/^### (.*$)/gm, '<h3>$1</h3>')
      .replace(/^## (.*$)/gm, '<h2>$1</h2>')
      .replace(/^# (.*$)/gm, '<h1>$1</h1>')
      // 粗体和斜体
      .replace(/\*\*\*(.*?)\*\*\*/g, '<strong><em>$1</em></strong>')
      .replace(/\*\*(.*?)\*\*/g, '<strong>$1</strong>')
      .replace(/\*(.*?)\*/g, '<em>$1</em>')
      // 代码块
      .replace(/```([\s\S]*?)```/g, '<pre><code>$1</code></pre>')
      .replace(/`(.*?)`/g, '<code>$1</code>')
      // 列表
      .replace(/^\- (.*$)/gm, '<li>$1</li>')
      .replace(/^\d+\. (.*$)/gm, '<li>$1</li>')
      // 换行
      .replace(/\n\n/g, '</p><p>')
      .replace(/\n/g, '<br>');

    // 包装列表项
    htmlBody = htmlBody.replace(/(<li>.*<\/li>)+/g, '<ul>$&</ul>');

    return `<!DOCTYPE html>
<html lang="zh-CN">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>${title}</title>
    <style>
        * {
            margin: 0;
            padding: 0;
            box-sizing: border-box;
        }
        body {
            font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, 'Helvetica Neue', Arial, sans-serif;
            line-height: 1.6;
            color: #333;
            max-width: 800px;
            margin: 0 auto;
            padding: 40px 20px;
            background: #fff;
        }
        h1 {
            font-size: 28px;
            margin-bottom: 24px;
            color: #1a1a1a;
            border-bottom: 2px solid #0088FF;
            padding-bottom: 12px;
        }
        h2 {
            font-size: 22px;
            margin: 24px 0 16px;
            color: #333;
        }
        h3 {
            font-size: 18px;
            margin: 20px 0 12px;
            color: #444;
        }
        p {
            margin: 12px 0;
        }
        ul, ol {
            margin: 12px 0;
            padding-left: 24px;
        }
        li {
            margin: 6px 0;
        }
        code {
            background: #f5f5f5;
            padding: 2px 6px;
            border-radius: 4px;
            font-family: 'SF Mono', Consolas, monospace;
            font-size: 14px;
        }
        pre {
            background: #f5f5f5;
            padding: 16px;
            border-radius: 8px;
            overflow-x: auto;
            margin: 16px 0;
        }
        pre code {
            background: none;
            padding: 0;
        }
        strong {
            font-weight: 600;
        }
        .header {
            text-align: center;
            margin-bottom: 32px;
        }
        .footer {
            margin-top: 40px;
            padding-top: 20px;
            border-top: 1px solid #eee;
            text-align: center;
            color: #999;
            font-size: 12px;
        }
    </style>
</head>
<body>
    <div class="header">
        <h1>${title}</h1>
        <p style="color: #666; font-size: 14px;">生成时间: ${new Date().toLocaleString('zh-CN')}</p>
    </div>
    <div class="content">
        <p>${htmlBody}</p>
    </div>
    <div class="footer">
        <p>由 JobPal AI 助手生成</p>
    </div>
</body>
</html>`;
  }

  /**
   * 将聊天记录转换为HTML
   */
  private convertChatToHTML(messages: ChatExportMessage[], title: string): string {
    let chatHtml = '';

    for (const msg of messages) {
      const isUser = msg.role === 'user';
      const bgColor = isUser ? '#0088FF' : '#F5F5F5';
      const textColor = isUser ? '#FFFFFF' : '#333333';
      const align = isUser ? 'flex-end' : 'flex-start';

      chatHtml += `
        <div style="display: flex; justify-content: ${align}; margin: 12px 0;">
            <div style="max-width: 80%; background: ${bgColor}; color: ${textColor}; padding: 12px 16px; border-radius: 16px;">
                <p style="margin: 0;">${this.escapeHtml(msg.content)}</p>
                <p style="margin: 4px 0 0; font-size: 11px; opacity: 0.7;">${msg.timestamp}</p>
            </div>
        </div>`;
    }

    return `<!DOCTYPE html>
<html lang="zh-CN">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>${title}</title>
    <style>
        body {
            font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, sans-serif;
            line-height: 1.5;
            color: #333;
            max-width: 600px;
            margin: 0 auto;
            padding: 20px;
            background: #fff;
        }
        h1 {
            text-align: center;
            font-size: 24px;
            margin-bottom: 24px;
            color: #1a1a1a;
        }
        .footer {
            margin-top: 32px;
            text-align: center;
            color: #999;
            font-size: 12px;
        }
    </style>
</head>
<body>
    <h1>${title}</h1>
    <div class="chat-container">
        ${chatHtml}
    </div>
    <div class="footer">
        <p>导出时间: ${new Date().toLocaleString('zh-CN')}</p>
        <p>由 JobPal AI 助手生成</p>
    </div>
</body>
</html>`;
  }

  private escapeHtml(text: string): string {
    return text
      .replace(/&/g, '&amp;')
      .replace(/</g, '&lt;')
      .replace(/>/g, '&gt;')
      .replace(/"/g, '&quot;')
      .replace(/'/g, '&#039;')
      .replace(/\n/g, '<br>');
  }

  /**
   * 获取导出文件列表
   */
  async getExportedFiles(): Promise<string[]> {
    try {
      const context = getContext() as common.UIAbilityContext;
      const filesDir = context.filesDir;

      const files: string[] = [];
      const dirStream = fileIo.listFileSync(filesDir);

      for (const fileName of dirStream) {
        if (fileName.endsWith('.html') || fileName.endsWith('.pdf')) {
          files.push(`${filesDir}/${fileName}`);
        }
      }

      return files;
    } catch (error) {
      console.error('Get exported files error:', JSON.stringify(error));
      return [];
    }
  }

  /**
   * 删除导出文件
   */
  async deleteExportedFile(filePath: string): Promise<boolean> {
    try {
      fileIo.unlinkSync(filePath);
      return true;
    } catch (error) {
      console.error('Delete exported file error:', JSON.stringify(error));
      return false;
    }
  }
}

interface ChatExportMessage {
  role: 'user' | 'assistant';
  content: string;
  timestamp: string;
}

export const pdfExportService = PDFExportService.getInstance();
