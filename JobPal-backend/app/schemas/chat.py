"""
Chat API schemas for AI assistant.
"""
from typing import List, Optional
from pydantic import BaseModel, Field


class ChatMessage(BaseModel):
    """A single chat message."""
    role: str = Field(..., description="Message role: 'user' or 'assistant'")
    content: str = Field(..., description="Message content")


class ChatRequest(BaseModel):
    """Chat request from client."""
    user_id: str = Field(..., description="Anonymous user ID from device")
    is_pro: bool = Field(default=False, description="Whether user has Pro subscription")
    scene_type: str = Field(
        default="general",
        description="Scene type: general, resume_optimize, job_analysis, interview_prep, interview_summary, offer_compare"
    )
    message: str = Field(..., description="User's message")
    context_summary: Optional[str] = Field(
        None, 
        description="JSON string containing user's job hunting context summary"
    )
    history: Optional[List[ChatMessage]] = Field(
        default=None,
        description="Previous conversation history (last 3-5 turns)"
    )
    persona: Optional[str] = Field(
        default=None,
        description="AI persona type: ice_queen, sweet_girl, eunuch_mode, bestie_big_sis, ceo_alpha, younger_puppy, royal_servant, consultant_pro"
    )
    persona_prompt: Optional[str] = Field(
        default=None,
        description="Custom system prompt for the selected persona"
    )


class ChatResponse(BaseModel):
    """Non-streaming chat response."""
    answer: str = Field(..., description="AI assistant's response")
    usage_count: int = Field(default=0, description="Current month's usage count")


class UsageInfo(BaseModel):
    """Usage information for rate limiting."""
    calls_used: int = Field(..., description="Number of AI calls used this month")
    calls_limit: int = Field(..., description="Monthly call limit")
    calls_remaining: int = Field(..., description="Remaining calls this month")
    is_pro: bool = Field(..., description="Whether user has Pro subscription")
