import { http } from '@kit.NetworkKit';
import { ChatHistoryItem, AIUsageInfo, AIPersonaType, AIPersonaTypeUtil } from '../models/ChatMessage';
import { dataManager } from './DataManager';

// API配置 - 与iOS版本保持一致
const API_BASE_URL = 'http://120.55.96.42:8000/api';

// AI服务类
export class AIService {
  private static instance: AIService;

  private constructor() {
  }

  static getInstance(): AIService {
    if (!AIService.instance) {
      AIService.instance = new AIService();
    }
    return AIService.instance;
  }

  // 发送聊天消息
  async sendMessage(
    message: string,
    sceneType: string = 'general',
    history: ChatHistoryItem[] = [],
    onStream?: (chunk: string) => void
  ): Promise<string> {
    const persona = dataManager.selectedPersona;
    const userId = this.getUserId();

    // 构建请求体，使用 snake_case 与后端匹配
    const historyData: HistoryItem[] = history.map((h: ChatHistoryItem): HistoryItem => {
      const item: HistoryItem = { role: h.role, content: h.content };
      return item;
    });
    const requestBody: ChatRequestBody = {
      user_id: userId,
      is_pro: dataManager.isPro,
      scene_type: sceneType,
      message: message,
      history: historyData,
      persona: persona,
      persona_prompt: AIPersonaTypeUtil.getSystemPrompt(persona)
    };

    // 每次请求创建新的 HttpRequest 对象，避免复用导致请求挂起
    const httpRequest = http.createHttp();

    try {
      console.info('AIService sendMessage: starting request to ' + `${API_BASE_URL}/ai/chat`);
      console.info('AIService sendMessage: requestBody=' + JSON.stringify(requestBody).substring(0, 500));

      // 使用流式请求，添加超时设置
      const response = await httpRequest.request(
        `${API_BASE_URL}/ai/chat`,
        {
          method: http.RequestMethod.POST,
          header: {
            'Content-Type': 'application/json',
            'Accept': 'text/event-stream',
            'X-User-Id': userId
          },
          extraData: JSON.stringify(requestBody),
          expectDataType: http.HttpDataType.STRING,
          connectTimeout: 30000,
          readTimeout: 120000
        }
      );

      console.info('AIService sendMessage: response code=' + response.responseCode);

      if (response.responseCode === 200) {
        const result = response.result as string;
        console.info('AIService sendMessage: response length=' + result.length);
        console.info('AIService sendMessage: response preview=' + result.substring(0, 500));
        // 处理SSE格式的响应
        const parsedContent = this.parseSSEResponse(result, onStream);
        console.info('AIService sendMessage: returning parsed content, length=' + parsedContent.length);
        httpRequest.destroy();
        return parsedContent;
      } else {
        console.error('AIService sendMessage: request failed with code=' + response.responseCode);
        httpRequest.destroy();
        throw new Error(`请求失败: ${response.responseCode}`);
      }
    } catch (error) {
      console.error('AI Service error:', JSON.stringify(error));
      httpRequest.destroy();
      throw new Error(error instanceof Error ? error.message : String(error));
    }
  }

  // 解析SSE响应
  // 后端格式: "event: message\ndata: {...}\n\n"
  private parseSSEResponse(data: string, onStream?: (chunk: string) => void): string {
    let fullContent = '';
    const lines = data.split(/\r?\n/);

    console.info('AIService parseSSEResponse: total lines=' + lines.length);

    for (const line of lines) {
      // 跳过 event: 行和空行
      if (line.startsWith('event:') || line.trim() === '') {
        continue;
      }

      // 处理 SSE 格式: "data: {...}" 或 "data: [DONE]"
      if (line.startsWith('data:')) {
        const jsonStr = line.substring(5).trim();
        if (jsonStr === '[DONE]' || jsonStr === '') {
          continue;
        }
        try {
          const parsed = JSON.parse(jsonStr) as Record<string, Object>;
          // 检查是否有错误
          if (parsed.error) {
            const errorObj = parsed.error as Record<string, string>;
            console.error('AI response error:', errorObj.message || JSON.stringify(errorObj));
            continue;
          }
          const content = this.extractContentFromParsed(parsed);
          if (content && content.length > 0) {
            fullContent += content;
            if (onStream) {
              onStream(content);
            }
          }
          // 检查是否完成（在提取内容之后）
          if (parsed.done === true) {
            console.info('AIService parseSSEResponse: done received, fullContent length=' + fullContent.length);
            break;
          }
        } catch (e) {
          console.error('AIService parseSSEResponse: JSON parse error for line:', line);
        }
      }
    }

    if (fullContent.length > 0) {
      console.info('AIService parseSSEResponse: final content length=' + fullContent.length);
      return fullContent;
    }

    try {
      const parsed = JSON.parse(data) as Record<string, Object>;
      const content = this.extractContentFromParsed(parsed);
      if (content && content.length > 0) {
        return content;
      }
    } catch (_e) {
    }

    return (data ?? '').trim();
  }

  private extractContentFromParsed(parsed: Record<string, Object>): string {
    const direct = (parsed.content ?? parsed.text ?? parsed.message ?? parsed.answer) as string;
    if (typeof direct === 'string' && direct.length > 0) {
      return direct;
    }

    const choices = parsed.choices as Array<Record<string, Object>>;
    if (Array.isArray(choices) && choices.length > 0) {
      const first = choices[0] as Record<string, Object>;
      const delta = first.delta as Record<string, Object>;
      const deltaContent = (delta?.content ?? delta?.text) as string;
      if (typeof deltaContent === 'string' && deltaContent.length > 0) {
        return deltaContent;
      }
      const msg = first.message as Record<string, Object>;
      const msgContent = (msg?.content ?? msg?.text) as string;
      if (typeof msgContent === 'string' && msgContent.length > 0) {
        return msgContent;
      }
    }

    const dataObj = parsed.data as Record<string, Object>;
    const dataContent = (dataObj?.content ?? dataObj?.text ?? dataObj?.message) as string;
    if (typeof dataContent === 'string' && dataContent.length > 0) {
      return dataContent;
    }

    return '';
  }

  // 解析职位描述
  async parseJobDescription(jdText: string): Promise<ParsedJobInfo> {
    const userId = this.getUserId();
    const httpRequest = http.createHttp();

    try {
      const response = await httpRequest.request(
        `${API_BASE_URL}/ai/jd/parse`,
        {
          method: http.RequestMethod.POST,
          header: {
            'Content-Type': 'application/json'
          },
          extraData: JSON.stringify({
            user_id: userId,
            is_pro: dataManager.isPro,
            jd_text: jdText
          }),
          expectDataType: http.HttpDataType.OBJECT
        }
      );

      if (response.responseCode === 200) {
        const result = response.result as Record<string, Object>;
        return result as ParsedJobInfo;
      } else {
        throw new Error(`解析失败: ${response.responseCode}`);
      }
    } catch (error) {
      console.error('Parse JD error:', JSON.stringify(error));
      throw new Error(error instanceof Error ? error.message : String(error));
    }
  }

  // 职位匹配分析
  async matchJobWithResume(jdText: string, resumeText: string): Promise<MatchResult> {
    const userId = this.getUserId();
    const httpRequest = http.createHttp();

    try {
      const response = await httpRequest.request(
        `${API_BASE_URL}/ai/jd/match`,
        {
          method: http.RequestMethod.POST,
          header: {
            'Content-Type': 'application/json'
          },
          extraData: JSON.stringify({
            user_id: userId,
            is_pro: dataManager.isPro,
            jd_text: jdText,
            resume_text: resumeText
          }),
          expectDataType: http.HttpDataType.OBJECT
        }
      );

      if (response.responseCode === 200) {
        const result = response.result as Record<string, Object>;
        return {
          matchScore: (result.match_score ?? result.matchScore ?? 0) as number,
          strengths: (result.strengths ?? []) as string[],
          weaknesses: (result.weaknesses ?? []) as string[],
          suggestions: (result.suggestions ?? []) as string[],
          analysis: (result.analysis ?? '') as string
        };
      } else {
        throw new Error(`匹配分析失败: ${response.responseCode}`);
      }
    } catch (error) {
      console.error('Match JD error:', JSON.stringify(error));
      throw new Error(error instanceof Error ? error.message : String(error));
    }
  }

  // 获取AI使用情况
  async getUsageInfo(): Promise<AIUsageInfo> {
    const userId = this.getUserId();
    const httpRequest = http.createHttp();

    try {
      const response = await httpRequest.request(
        `${API_BASE_URL}/ai/chat/usage`,
        {
          method: http.RequestMethod.GET,
          header: {
            'Content-Type': 'application/json',
            'X-User-Id': userId
          },
          expectDataType: http.HttpDataType.OBJECT
        }
      );

      if (response.responseCode === 200) {
        const result = response.result as Record<string, Object>;
        return {
          callsUsed: result.calls_used as number ?? 0,
          callsLimit: result.calls_limit as number ?? 100,
          callsRemaining: result.calls_remaining as number ?? 100,
          isPro: result.is_pro as boolean ?? false
        };
      } else {
        throw new Error(`获取使用情况失败: ${response.responseCode}`);
      }
    } catch (error) {
      console.error('Get usage error:', JSON.stringify(error));
      // 返回默认值
      return {
        callsUsed: 0,
        callsLimit: 100,
        callsRemaining: 100,
        isPro: false
      };
    }
  }

  // 获取用户ID（使用持久化的匿名ID）
  private getUserId(): string {
    // 使用 DataManager 中持久化的匿名ID
    const anonymousId = dataManager.anonymousId;
    if (anonymousId && anonymousId.length > 0) {
      return anonymousId;
    }
    // 如果还没有初始化，返回临时ID（不应该发生）
    return 'harmony_temp_' + Date.now().toString();
  }

  // 从URL解析职位信息
  async parseJobFromURL(url: string): Promise<ParsedJobInfo> {
    const userId = this.getUserId();
    const httpRequest = http.createHttp();

    try {
      const response = await httpRequest.request(
        `${API_BASE_URL}/ai/jd/parse-url`,
        {
          method: http.RequestMethod.POST,
          header: {
            'Content-Type': 'application/json'
          },
          extraData: JSON.stringify({
            user_id: userId,
            is_pro: dataManager.isPro,
            url: url
          }),
          expectDataType: http.HttpDataType.OBJECT
        }
      );

      if (response.responseCode === 200) {
        const result = response.result as Record<string, Object>;
        return {
          companyName: result.company_name as string ?? result.companyName as string,
          position: result.job_title as string ?? result.position as string,
          salary: result.salary_range as string ?? result.salary as string,
          location: result.location as string,
          description: result.raw_text_cleaned as string ?? result.description as string,
          sourceUrl: url
        };
      } else {
        throw new Error(`URL解析失败: ${response.responseCode}`);
      }
    } catch (error) {
      console.error('Parse URL error:', JSON.stringify(error));
      throw new Error(error instanceof Error ? error.message : String(error));
    }
  }

  // 解析面试信息
  async parseInterviewInfo(text: string): Promise<ParsedInterviewInfo> {
    const userId = this.getUserId();
    const httpRequest = http.createHttp();

    try {
      const response = await httpRequest.request(
        `${API_BASE_URL}/ai/interview/parse`,
        {
          method: http.RequestMethod.POST,
          header: {
            'Content-Type': 'application/json'
          },
          extraData: JSON.stringify({
            user_id: userId,
            is_pro: dataManager.isPro,
            text: text
          }),
          expectDataType: http.HttpDataType.OBJECT
        }
      );

      if (response.responseCode === 200) {
        const result = response.result as Record<string, Object>;
        return {
          date: result.date as string,
          startTime: result.start_time as string ?? result.startTime as string,
          endTime: result.end_time as string ?? result.endTime as string,
          interviewType: result.interview_type as string ?? result.interviewType as string,
          interviewForm: result.interview_form as string ?? result.interviewForm as string,
          location: result.location as string,
          onlineUrl: result.online_url as string ?? result.onlineUrl as string,
          notes: result.notes as string
        };
      } else {
        throw new Error(`面试解析失败: ${response.responseCode}`);
      }
    } catch (error) {
      console.error('Parse interview error:', JSON.stringify(error));
      throw new Error(error instanceof Error ? error.message : String(error));
    }
  }

  // 销毁资源（保留接口兼容性，但不再需要销毁共享的httpRequest）
  destroy(): void {
    // 每次请求都创建新的httpRequest，无需手动销毁
  }
}

// 解析后的职位信息
export interface ParsedJobInfo {
  companyName?: string;
  position?: string;
  salary?: string;
  location?: string;
  description?: string;
  requirements?: string[];
  benefits?: string[];
  sourceUrl?: string;
}

// 解析后的面试信息
export interface ParsedInterviewInfo {
  date?: string;
  startTime?: string;
  endTime?: string;
  interviewType?: string;
  interviewForm?: string;
  location?: string;
  onlineUrl?: string;
  notes?: string;
}

// 匹配结果
export interface MatchResult {
  matchScore: number;
  strengths: string[];
  weaknesses: string[];
  suggestions: string[];
  analysis: string;
}

// 请求体接口
interface HistoryItem {
  role: string;
  content: string;
}

interface ChatRequestBody {
  user_id: string;
  is_pro: boolean;
  scene_type: string;
  message: string;
  history: HistoryItem[];
  persona: AIPersonaType;
  persona_prompt: string;
}

// 导出单例
export const aiService = AIService.getInstance();
