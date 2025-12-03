"""
AI service with streaming support for Alibaba Cloud DashScope.
"""
import json
from typing import Generator, Optional
from loguru import logger
import dashscope
from dashscope import Generation
from app.config import get_settings
from app.services.prompts import (
    RESUME_OPTIMIZE_PROMPT,
    JD_MATCH_PROMPT,
    JD_PARSE_PROMPT,
    INTERVIEW_PARSE_PROMPT
)

settings = get_settings()
dashscope.api_key = settings.dashscope_api_key


class AIStreamService:
    """Service for streaming AI responses using Tongyi Qianwen."""
    
    def __init__(self):
        self.model = settings.ai_model_name
    
    def _stream_call(
        self,
        system_prompt: str,
        user_prompt: str,
        temperature: float = 0.7,
        timeout: int = 120,
        max_tokens: int = 4096
    ) -> Generator[dict, None, None]:
        """
        Call the AI model with streaming and yield chunks.
        
        Yields:
            dict with 'content', 'done', 'usage' keys
        """
        try:
            responses = Generation.call(
                model=self.model,
                messages=[
                    {"role": "system", "content": system_prompt},
                    {"role": "user", "content": user_prompt}
                ],
                temperature=temperature,
                max_tokens=max_tokens,  # 增加输出 token 限制，防止截断
                result_format="message",
                stream=True,
                incremental_output=True,
                timeout=timeout
            )
            
            for response in responses:
                if response.status_code == 200:
                    content = response.output.choices[0].message.content
                    finish_reason = response.output.choices[0].finish_reason
                    
                    yield {
                        "content": content,
                        "done": finish_reason == "stop",
                        "usage": {
                            "input_tokens": response.usage.input_tokens,
                            "output_tokens": response.usage.output_tokens
                        } if finish_reason == "stop" else None
                    }
                else:
                    yield {
                        "content": "",
                        "done": True,
                        "error": {
                            "code": response.code,
                            "message": response.message
                        }
                    }
                    break
                    
        except Exception as e:
            logger.error(f"Streaming error: {str(e)}")
            yield {
                "content": "",
                "done": True,
                "error": {
                    "code": "MODEL_ERROR",
                    "message": str(e)
                }
            }
    
    def stream_optimize_resume(
        self,
        resume_text: str,
        target_job_title: Optional[str] = None,
        target_jd_text: Optional[str] = None,
        language: str = "zh",
        tone: str = "professional",
    ) -> Generator[dict, None, None]:
        """Stream resume optimization response."""
        user_prompt = f"""
请优化以下简历内容：

## 原始简历
{resume_text}

## 优化要求
- 输出语言：{"中文" if language == "zh" else "英文"}
- 语气风格：{tone}
"""
        if target_job_title:
            user_prompt += f"- 目标职位：{target_job_title}\n"
        if target_jd_text:
            user_prompt += f"\n## 目标职位描述（JD）\n{target_jd_text}\n"
        
        yield from self._stream_call(RESUME_OPTIMIZE_PROMPT, user_prompt, 0.7)
    
    def stream_match_jd(
        self,
        resume_text: str,
        jd_text: str,
        job_title: Optional[str] = None,
        output_language: str = "zh"
    ) -> Generator[dict, None, None]:
        """Stream JD matching analysis."""
        user_prompt = f"""
请分析以下简历与职位的匹配度：

## 简历内容
{resume_text}

## 职位描述（JD）
{jd_text}
"""
        if job_title:
            user_prompt += f"\n## 职位名称\n{job_title}\n"
        
        lang_text = "中文" if output_language == 'zh' else "英文"
        user_prompt += f"\n请用{lang_text}输出分析结果。"
        
        yield from self._stream_call(JD_MATCH_PROMPT, user_prompt, 0.5)
    
    def stream_parse_jd(
        self,
        jd_text: str,
        source: Optional[str] = None
    ) -> Generator[dict, None, None]:
        """Stream JD parsing."""
        user_prompt = f"""
请解析以下职位描述（JD）并提取结构化信息：

## JD 原文
{jd_text}
"""
        if source:
            user_prompt += f"\n数据来源：{source}"
        
        yield from self._stream_call(JD_PARSE_PROMPT, user_prompt, 0.3)
    
    def stream_parse_interview(
        self,
        raw_text: str,
        related_job_title: Optional[str] = None,
        related_company_name: Optional[str] = None,
        output_language: str = "zh"
    ) -> Generator[dict, None, None]:
        """Stream interview info parsing."""
        # 记录输入日志
        logger.info("=" * 50)
        logger.info("[Interview Parse] 开始解析面试通知")
        logger.info(f"[Interview Parse] 原始文本:\n{raw_text}")
        logger.info(f"[Interview Parse] 相关职位: {related_job_title}")
        logger.info(f"[Interview Parse] 相关公司: {related_company_name}")
        logger.info("=" * 50)
        
        user_prompt = f"""
请解析以下面试通知信息：

## 原始文本
{raw_text}
"""
        if related_job_title:
            user_prompt += f"\n相关职位：{related_job_title}"
        if related_company_name:
            user_prompt += f"\n相关公司：{related_company_name}"
        
        lang_text = "中文" if output_language == 'zh' else "英文"
        user_prompt += f"\n\n请用{lang_text}输出解析结果。"
        
        # 收集完整响应用于日志
        full_content = ""
        for chunk in self._stream_call(INTERVIEW_PARSE_PROMPT, user_prompt, 0.3):
            if chunk.get("content"):
                full_content += chunk["content"]
            if chunk.get("done"):
                # 记录输出日志
                logger.info("=" * 50)
                logger.info("[Interview Parse] 解析完成")
                logger.info(f"[Interview Parse] AI 输出:\n{full_content}")
                logger.info("=" * 50)
            yield chunk
