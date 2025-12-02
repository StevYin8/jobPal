"""
Rate limiting service for AI usage.
"""
from datetime import datetime, date
from typing import Tuple, Optional
from sqlalchemy.orm import Session
from app.models.user import User
from app.models.ai_usage import AIUsageDaily, AILog
from app.config import get_settings

settings = get_settings()


class RateLimitExceeded(Exception):
    """Exception raised when rate limit is exceeded."""
    
    def __init__(self, message: str, limit_type: str, current: int, limit: int):
        self.message = message
        self.limit_type = limit_type  # 'calls' or 'tokens'
        self.current = current
        self.limit = limit
        super().__init__(message)


class RateLimiter:
    """Service for rate limiting AI usage."""
    
    def __init__(self, db: Session):
        self.db = db
    
    def get_or_create_daily_usage(self, user_id: int) -> AIUsageDaily:
        """
        Get or create daily usage record for user.
        
        Args:
            user_id: User database ID
        
        Returns:
            AIUsageDaily record for today
        """
        today = date.today()
        
        usage = self.db.query(AIUsageDaily).filter(
            AIUsageDaily.user_id == user_id,
            AIUsageDaily.date == today
        ).first()
        
        if usage is None:
            now = datetime.utcnow()
            usage = AIUsageDaily(
                user_id=user_id,
                date=today,
                calls_used=0,
                tokens_input=0,
                tokens_output=0,
                created_at=now,
                updated_at=now
            )
            self.db.add(usage)
            self.db.commit()
            self.db.refresh(usage)
        
        return usage
    
    def check_limit(self, user: User) -> AIUsageDaily:
        """
        Check if user has exceeded their daily limit.
        
        Args:
            user: User instance
        
        Returns:
            AIUsageDaily record if within limit
        
        Raises:
            RateLimitExceeded: If limit is exceeded
        """
        usage = self.get_or_create_daily_usage(user.id)
        
        # Pro users have unlimited access - skip rate limit check
        if user.is_pro:
            return usage
        
        # Get limits for free tier users
        call_limit = settings.ai_daily_call_limit_free
        token_limit = settings.ai_daily_tokens_limit_free
        
        # Check call limit
        if usage.calls_used >= call_limit:
            raise RateLimitExceeded(
                message="Daily AI call limit reached",
                limit_type="calls",
                current=usage.calls_used,
                limit=call_limit
            )
        
        # Check token limit
        total_tokens = usage.tokens_input + usage.tokens_output
        if total_tokens >= token_limit:
            raise RateLimitExceeded(
                message="Daily AI token limit reached",
                limit_type="tokens",
                current=total_tokens,
                limit=token_limit
            )
        
        return usage
    
    def record_usage(
        self,
        usage: AIUsageDaily,
        input_tokens: int,
        output_tokens: int
    ) -> None:
        """
        Update usage record after successful AI call.
        
        Args:
            usage: AIUsageDaily record to update
            input_tokens: Number of input tokens used
            output_tokens: Number of output tokens used
        """
        usage.calls_used += 1
        usage.tokens_input += input_tokens
        usage.tokens_output += output_tokens
        usage.updated_at = datetime.utcnow()
        self.db.commit()
    
    def log_ai_call(
        self,
        user_id: int,
        task_type: str,
        model_name: str,
        prompt_tokens: int,
        completion_tokens: int,
        status: str,
        error_code: Optional[str] = None,
        error_message: Optional[str] = None
    ) -> AILog:
        """
        Create a log entry for an AI call.
        
        Args:
            user_id: User database ID
            task_type: Type of AI task
            model_name: Name of AI model used
            prompt_tokens: Number of prompt tokens
            completion_tokens: Number of completion tokens
            status: Call status ('success', 'rate_limited', 'error')
            error_code: Error code if failed
            error_message: Error message if failed
        
        Returns:
            Created AILog record
        """
        log = AILog(
            user_id=user_id,
            task_type=task_type,
            model_name=model_name,
            prompt_tokens=prompt_tokens,
            completion_tokens=completion_tokens,
            total_tokens=prompt_tokens + completion_tokens,
            status=status,
            error_code=error_code,
            error_message=error_message,
            created_at=datetime.utcnow()
        )
        self.db.add(log)
        self.db.commit()
        self.db.refresh(log)
        return log
    
    def get_remaining_quota(self, user: User) -> dict:
        """
        Get remaining quota for user.
        
        Returns:
            Dict with remaining calls and tokens
        """
        usage = self.get_or_create_daily_usage(user.id)
        
        # Pro users have unlimited quota
        if user.is_pro:
            return {
                "calls_remaining": 999999,
                "calls_limit": 999999,
                "tokens_remaining": 999999,
                "tokens_limit": 999999,
                "date": str(usage.date),
                "is_pro": True
            }
        
        call_limit = settings.ai_daily_call_limit_free
        token_limit = settings.ai_daily_tokens_limit_free
        
        return {
            "calls_remaining": max(0, call_limit - usage.calls_used),
            "calls_limit": call_limit,
            "tokens_remaining": max(0, token_limit - (usage.tokens_input + usage.tokens_output)),
            "tokens_limit": token_limit,
            "date": str(usage.date),
            "is_pro": False
        }
    
    def get_current_usage(self, user: User) -> Optional[dict]:
        """
        Get current usage for user.
        
        Args:
            user: User instance
        
        Returns:
            Dict with usage info or None
        """
        today = date.today()
        
        usage = self.db.query(AIUsageDaily).filter(
            AIUsageDaily.user_id == user.id,
            AIUsageDaily.date == today
        ).first()
        
        if not usage:
            # Return default values for new user
            calls_limit = 999999 if user.is_pro else settings.ai_daily_call_limit_free
            return {
                "calls_used": 0,
                "calls_limit": calls_limit,
                "date": str(today)
            }
        
        # Calculate limits based on user type
        calls_limit = 999999 if user.is_pro else settings.ai_daily_call_limit_free
        
        return {
            "calls_used": usage.calls_used,
            "calls_limit": calls_limit,
            "date": str(usage.date)
        }
