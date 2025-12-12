"""
OCR routes for text extraction from images.
Uses multiple OCR providers with fallback support.
"""
import base64
import io
from fastapi import APIRouter, HTTPException
from pydantic import BaseModel, Field
from typing import Optional
from loguru import logger

router = APIRouter(prefix="/ocr", tags=["OCR"])


class OCRRequest(BaseModel):
    """OCR request with base64 encoded image."""
    image_base64: str = Field(..., description="Base64 encoded image data")


class OCRResponse(BaseModel):
    """OCR response with extracted text."""
    success: bool
    text: str
    confidence: Optional[float] = None


async def extract_text_with_openai(image_base64: str) -> str:
    """
    Extract text using OpenAI GPT-4 Vision.
    This is a reliable fallback that works with any image.
    """
    import httpx
    import os
    
    api_key = os.environ.get("OPENAI_API_KEY")
    if not api_key:
        raise ValueError("OPENAI_API_KEY not configured")
    
    async with httpx.AsyncClient() as client:
        response = await client.post(
            "https://api.openai.com/v1/chat/completions",
            headers={
                "Authorization": f"Bearer {api_key}",
                "Content-Type": "application/json"
            },
            json={
                "model": "gpt-4o-mini",
                "messages": [
                    {
                        "role": "user",
                        "content": [
                            {
                                "type": "text",
                                "text": "请提取这张图片中的所有文字内容，保持原有的格式和换行。只返回提取的文字，不要添加任何解释或说明。"
                            },
                            {
                                "type": "image_url",
                                "image_url": {
                                    "url": f"data:image/jpeg;base64,{image_base64}"
                                }
                            }
                        ]
                    }
                ],
                "max_tokens": 4096
            },
            timeout=60.0
        )
        
        if response.status_code == 200:
            result = response.json()
            return result["choices"][0]["message"]["content"]
        else:
            raise ValueError(f"OpenAI API error: {response.status_code}")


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
        
        # Try OpenAI Vision first (most reliable for complex layouts)
        try:
            text = await extract_text_with_openai(request.image_base64)
            if text:
                logger.info(f"OCR successful via OpenAI, extracted {len(text)} chars")
                return OCRResponse(success=True, text=text, confidence=0.95)
        except Exception as e:
            logger.warning(f"OpenAI OCR failed: {e}")
        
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
