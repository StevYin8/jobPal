"""
OCR routes for text extraction from images.
Uses multiple OCR providers with fallback support.
"""
import asyncio
import base64
import os
import tempfile
from fastapi import APIRouter, HTTPException
from pydantic import BaseModel, Field
from typing import Optional
from loguru import logger
import dashscope
from dashscope import MultiModalConversation

from app.config import get_settings

router = APIRouter(prefix="/ocr", tags=["OCR"])

settings = get_settings()
dashscope.api_key = settings.dashscope_api_key


class OCRRequest(BaseModel):
    """OCR request with base64 encoded image."""
    image_base64: str = Field(..., description="Base64 encoded image data")


class OCRResponse(BaseModel):
    """OCR response with extracted text."""
    success: bool
    text: str
    confidence: Optional[float] = None


def _detect_image_suffix(image_data: bytes) -> str:
    """Infer the file suffix from image bytes for temporary OCR uploads."""
    if image_data.startswith(b"\xff\xd8\xff"):
        return ".jpg"
    if image_data.startswith(b"\x89PNG\r\n\x1a\n"):
        return ".png"
    if image_data.startswith((b"GIF87a", b"GIF89a")):
        return ".gif"
    if image_data.startswith(b"RIFF") and image_data[8:12] == b"WEBP":
        return ".webp"
    return ".jpg"


def _extract_multimodal_text(content) -> str:
    if isinstance(content, str):
        return content.strip()

    if isinstance(content, dict):
        text = content.get("text")
        return text.strip() if isinstance(text, str) else ""

    if isinstance(content, list):
        parts = []
        for item in content:
            if isinstance(item, str) and item.strip():
                parts.append(item.strip())
            elif isinstance(item, dict):
                text = item.get("text")
                if isinstance(text, str) and text.strip():
                    parts.append(text.strip())
        return "\n".join(parts).strip()

    return ""


def _extract_text_with_dashscope_sync(image_data: bytes) -> str:
    suffix = _detect_image_suffix(image_data)
    temp_path = None

    try:
        with tempfile.NamedTemporaryFile(delete=False, suffix=suffix) as temp_file:
            temp_file.write(image_data)
            temp_path = temp_file.name

        response = MultiModalConversation.call(
            model=settings.ai_model_name,
            messages=[
                {
                    "role": "system",
                    "content": [{"text": "你是一个精确的 OCR 助手，只返回图片中的文字内容。"}],
                },
                {
                    "role": "user",
                    "content": [
                        {"image": f"file://{temp_path}"},
                        {
                            "text": (
                                "请提取这张图片中的所有文字内容，保持原有的格式和换行。"
                                "只返回提取的文字，不要添加任何解释或说明。"
                            )
                        },
                    ],
                },
            ],
        )

        if response.status_code != 200:
            raise ValueError(f"DashScope API error: {response.code} - {response.message}")

        content = response.output.choices[0].message.content
        text = _extract_multimodal_text(content)
        if not text:
            raise ValueError("DashScope OCR returned empty text")
        return text
    finally:
        if temp_path and os.path.exists(temp_path):
            os.unlink(temp_path)


async def extract_text_with_dashscope(image_base64: str) -> str:
    """
    Extract text using DashScope multimodal OCR.
    """
    image_data = base64.b64decode(image_base64)
    return await asyncio.to_thread(_extract_text_with_dashscope_sync, image_data)


async def extract_text_with_baidu(image_base64: str) -> str:
    """
    Extract text using Baidu OCR API.
    Requires BAIDU_OCR_API_KEY and BAIDU_OCR_SECRET_KEY.
    """
    import httpx
    import os
    
    api_key = os.environ.get("BAIDU_OCR_API_KEY")
    secret_key = os.environ.get("BAIDU_OCR_SECRET_KEY")
    
    if not api_key or not secret_key:
        raise ValueError("Baidu OCR credentials not configured")
    
    # Get access token
    async with httpx.AsyncClient() as client:
        token_response = await client.get(
            "https://aip.baidubce.com/oauth/2.0/token",
            params={
                "grant_type": "client_credentials",
                "client_id": api_key,
                "client_secret": secret_key
            }
        )
        
        if token_response.status_code != 200:
            raise ValueError("Failed to get Baidu access token")
        
        access_token = token_response.json()["access_token"]
        
        # Call OCR API
        ocr_response = await client.post(
            f"https://aip.baidubce.com/rest/2.0/ocr/v1/accurate_basic?access_token={access_token}",
            headers={"Content-Type": "application/x-www-form-urlencoded"},
            data={"image": image_base64},
            timeout=30.0
        )
        
        if ocr_response.status_code == 200:
            result = ocr_response.json()
            if "words_result" in result:
                texts = [item["words"] for item in result["words_result"]]
                return "\n".join(texts)
        
        raise ValueError(f"Baidu OCR error: {ocr_response.status_code}")


@router.post("/extract", response_model=OCRResponse)
async def extract_text(request: OCRRequest):
    """
    Extract text from image using OCR.
    Tries multiple providers with fallback.
    """
    try:
        # Validate base64 data
        try:
            image_data = base64.b64decode(request.image_base64)
            if len(image_data) < 100:
                raise ValueError("Image data too small")
        except Exception as e:
            raise HTTPException(status_code=400, detail=f"Invalid base64 image data: {str(e)}")
        
        text = ""
        
        # Try DashScope multimodal OCR first
        try:
            text = await extract_text_with_dashscope(request.image_base64)
            if text:
                logger.info(f"OCR successful via DashScope, extracted {len(text)} chars")
                return OCRResponse(success=True, text=text, confidence=0.95)
        except Exception as e:
            logger.warning(f"DashScope OCR failed: {e}")
        
        # Fallback to Baidu OCR
        try:
            text = await extract_text_with_baidu(request.image_base64)
            if text:
                logger.info(f"OCR successful via Baidu, extracted {len(text)} chars")
                return OCRResponse(success=True, text=text, confidence=0.90)
        except Exception as e:
            logger.warning(f"Baidu OCR failed: {e}")
        
        # All providers failed
        if not text:
            return OCRResponse(success=False, text="", confidence=0)
        
        return OCRResponse(success=True, text=text)
        
    except HTTPException:
        raise
    except Exception as e:
        logger.error(f"OCR error: {e}")
        raise HTTPException(status_code=500, detail=f"OCR processing failed: {str(e)}")
