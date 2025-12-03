"""
AI service for interacting with Alibaba Cloud DashScope (Tongyi Qianwen).
"""
import json
import re
from typing import Dict, Any, Optional, Tuple
from loguru import logger
import dashscope
from dashscope import Generation
from app.config import get_settings
from app.services.prompts import (
    RESUME_OPTIMIZE_PROMPT,
    JD_MATCH_PROMPT,
    JD_MATCH_INFER_PROMPT,
    JD_PARSE_PROMPT,
    INTERVIEW_PARSE_PROMPT
)

settings = get_settings()

# Configure DashScope
dashscope.api_key = settings.dashscope_api_key


class AIServiceError(Exception):
    """Exception raised when AI service encounters an error."""
    
    def __init__(self, message: str, code: str = "MODEL_ERROR"):
        self.message = message
        self.code = code
        super().__init__(message)


class AIService:
    """Service for AI-powered text processing using Tongyi Qianwen."""
    
    def __init__(self):
        self.model = settings.ai_model_name
    
    def _call_model(
        self,
        system_prompt: str,
        user_prompt: str,
        temperature: float = 0.7
    ) -> Tuple[str, Dict[str, int]]:
        """
        Call the AI model and return response with usage info.
        
        Args:
            system_prompt: System instructions
            user_prompt: User input
            temperature: Response randomness (0-1)
        
        Returns:
            Tuple of (response_text, usage_dict)
        
        Raises:
            AIServiceError: If API call fails
        """
        try:
            response = Generation.call(
                model=self.model,
                messages=[
                    {"role": "system", "content": system_prompt},
                    {"role": "user", "content": user_prompt}
                ],
                temperature=temperature,
                result_format="message"
            )
            
            if response.status_code != 200:
                logger.error(f"DashScope API error: {response.code} - {response.message}")
                raise AIServiceError(
                    message=f"AI model error: {response.message}",
                    code="MODEL_ERROR"
                )
            
            # Extract response text
            content = response.output.choices[0].message.content
            
            # Extract usage info
            usage = {
                "input_tokens": response.usage.input_tokens,
                "output_tokens": response.usage.output_tokens,
                "total_tokens": response.usage.total_tokens
            }
            
            return content, usage
            
        except Exception as e:
            if isinstance(e, AIServiceError):
                raise
            logger.error(f"DashScope API exception: {str(e)}")
            raise AIServiceError(
                message=f"AI service error: {str(e)}",
                code="MODEL_ERROR"
            )
    
    def _parse_json_response(self, text: str) -> Dict[str, Any]:
        """
        Parse JSON from AI response, handling markdown code blocks.
        
        Args:
            text: Raw AI response text
        
        Returns:
            Parsed JSON dict
        
        Raises:
            AIServiceError: If parsing fails
        """
        # Try to extract JSON from markdown code block
        json_match = re.search(r'```(?:json)?\s*([\s\S]*?)\s*```', text)
        if json_match:
            text = json_match.group(1)
        
        # Clean up common issues
        text = text.strip()
        
        try:
            return json.loads(text)
        except json.JSONDecodeError as e:
            logger.error(f"Failed to parse JSON response: {e}\nRaw text: {text[:500]}")
            raise AIServiceError(
                message="Failed to parse AI response",
                code="MODEL_ERROR"
            )
    
    def optimize_resume(
        self,
        resume_text: str,
        target_job_title: Optional[str] = None,
        target_jd_text: Optional[str] = None,
        language: str = "zh",
        tone: str = "professional",
        sections: Optional[list] = None
    ) -> Tuple[Dict[str, Any], Dict[str, int]]:
        """
        Optimize resume text.
        
        Returns:
            Tuple of (optimized_resume_dict, usage_dict)
        """
        # Build user prompt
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
        
        if sections:
            user_prompt += f"- 需要优化的部分：{', '.join(sections)}\n"
        
        response_text, usage = self._call_model(
            system_prompt=RESUME_OPTIMIZE_PROMPT,
            user_prompt=user_prompt,
            temperature=0.7
        )
        
        result = self._parse_json_response(response_text)
        return result, usage
    
    def match_jd(
        self,
        resume_text: str,
        jd_text: str,
        job_title: Optional[str] = None,
        output_language: str = "zh"
    ) -> Tuple[Dict[str, Any], Dict[str, int]]:
        """
        Analyze resume-JD match.
        
        Returns:
            Tuple of (match_result_dict, usage_dict)
        """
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
        
        response_text, usage = self._call_model(
            system_prompt=JD_MATCH_PROMPT,
            user_prompt=user_prompt,
            temperature=0.5
        )
        
        result = self._parse_json_response(response_text)
        return result, usage
    
    def match_jd_infer(
        self,
        resume_text: str,
        job_title: Optional[str] = None,
        company_name: Optional[str] = None,
        location: Optional[str] = None,
        salary: Optional[str] = None,
        output_language: str = "zh"
    ) -> Tuple[Dict[str, Any], Dict[str, int]]:
        """
        Analyze resume match using inferred job requirements.
        Used when no JD text is available.
        
        Returns:
            Tuple of (match_result_dict, usage_dict)
        """
        user_prompt = f"""
请根据职位基本信息，推断该类职位的市场典型要求，并分析简历的匹配度：

## 简历内容
{resume_text}

## 职位基本信息
"""
        
        if job_title:
            user_prompt += f"- 职位名称：{job_title}\n"
        if company_name:
            user_prompt += f"- 公司名称：{company_name}\n"
        if location:
            user_prompt += f"- 工作地点：{location}\n"
        if salary:
            user_prompt += f"- 薪资范围：{salary}\n"
        
        lang_text = "中文" if output_language == 'zh' else "英文"
        user_prompt += f"\n请用{lang_text}输出分析结果。"
        
        response_text, usage = self._call_model(
            system_prompt=JD_MATCH_INFER_PROMPT,
            user_prompt=user_prompt,
            temperature=0.5
        )
        
        result = self._parse_json_response(response_text)
        return result, usage
    
    def parse_jd(
        self,
        jd_text: str,
        source: Optional[str] = None
    ) -> Tuple[Dict[str, Any], Dict[str, int]]:
        """
        Parse JD into structured format.
        
        Returns:
            Tuple of (parsed_jd_dict, usage_dict)
        """
        user_prompt = f"""
请解析以下职位描述（JD）并提取结构化信息：

## JD 原文
{jd_text}
"""
        
        if source:
            user_prompt += f"\n数据来源：{source}"
        
        response_text, usage = self._call_model(
            system_prompt=JD_PARSE_PROMPT,
            user_prompt=user_prompt,
            temperature=0.3
        )
        
        result = self._parse_json_response(response_text)
        return result, usage
    
    def parse_interview(
        self,
        raw_text: str,
        related_job_title: Optional[str] = None,
        related_company_name: Optional[str] = None,
        output_language: str = "zh"
    ) -> Tuple[Dict[str, Any], Dict[str, int]]:
        """
        Parse interview notification text.
        
        Returns:
            Tuple of (interview_info_dict, usage_dict)
        """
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
        
        # Log AI request
        print("=" * 60)
        print("[AIService] 发送面试解析请求到AI模型")
        print(f"[AIService] System Prompt:\n{INTERVIEW_PARSE_PROMPT[:500]}...")
        print(f"[AIService] User Prompt:\n{user_prompt}")
        print("=" * 60)
        
        response_text, usage = self._call_model(
            system_prompt=INTERVIEW_PARSE_PROMPT,
            user_prompt=user_prompt,
            temperature=0.3
        )
        
        # Log AI response
        print("=" * 60)
        print("[AIService] 收到AI模型响应")
        print(f"[AIService] Raw Response:\n{response_text}")
        print(f"[AIService] Token Usage: {usage}")
        print("=" * 60)
        
        result = self._parse_json_response(response_text)
        
        # Log parsed result
        print("=" * 60)
        print("[AIService] 解析后的JSON结果")
        for key, value in result.items():
            print(f"[AIService]   {key}: {value}")
        print("=" * 60)
        
        return result, usage
