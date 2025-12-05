"""
Rate limiting service for AI usage.
"""
from datetime import datetime, date
from typing import Tuple, Optional
from sqlalchemy.orm import Session
from sqlalchemy import func
from app.models.user import User
from app.models.ai_usage import AIUsageDaily, AILog, AIUsageMonthly, AIPersonaUsageMonthly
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
    
    def get_monthly_usage(self, user_id: int) -> dict:
        """
        Get aggregated monthly usage for user.
        
        Args:
            user_id: User database ID
        
        Returns:
            Dict with monthly calls_used and tokens
        """
        today = date.today()
        first_day_of_month = today.replace(day=1)
        
        # Aggregate all daily usage records for current month
        result = self.db.query(
            func.coalesce(func.sum(AIUsageDaily.calls_used), 0).label('calls_used'),
            func.coalesce(func.sum(AIUsageDaily.tokens_input), 0).label('tokens_input'),
            func.coalesce(func.sum(AIUsageDaily.tokens_output), 0).label('tokens_output')
        ).filter(
            AIUsageDaily.user_id == user_id,
            AIUsageDaily.date >= first_day_of_month
        ).first()
        
        return {
            "calls_used": result.calls_used if result else 0,
            "tokens_input": result.tokens_input if result else 0,
            "tokens_output": result.tokens_output if result else 0
        }
    
    def check_limit(self, user: User) -> AIUsageDaily:
        """
        Check if user has exceeded their monthly limit.
        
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
        
        # Get monthly usage for free tier users
        monthly_usage = self.get_monthly_usage(user.id)
        call_limit = settings.ai_monthly_call_limit_free
        token_limit = settings.ai_monthly_tokens_limit_free
        
        # Check call limit
        if monthly_usage["calls_used"] >= call_limit:
            raise RateLimitExceeded(
                message="Monthly AI call limit reached",
                limit_type="calls",
                current=monthly_usage["calls_used"],
                limit=call_limit
            )
        
        # Check token limit
        total_tokens = monthly_usage["tokens_input"] + monthly_usage["tokens_output"]
        if total_tokens >= token_limit:
            raise RateLimitExceeded(
                message="Monthly AI token limit reached",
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
        error_message: Optional[str] = None,
        persona_type: Optional[str] = None
    ) -> AILog:
        """
        Create a log entry for an AI call and update monthly statistics.
        
        Args:
            user_id: User database ID
            task_type: Type of AI task
            model_name: Name of AI model used
            prompt_tokens: Number of prompt tokens
            completion_tokens: Number of completion tokens
            status: Call status ('success', 'rate_limited', 'error')
            error_code: Error code if failed
            error_message: Error message if failed
            persona_type: AI persona type (e.g., 'ice_queen', 'consultant_pro')
        
        Returns:
            Created AILog record
        """
        log = AILog(
            user_id=user_id,
            task_type=task_type,
            persona_type=persona_type,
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
        
        # Update monthly statistics for successful calls
        if status == "success":
            self._update_monthly_usage(
                user_id=user_id,
                input_tokens=prompt_tokens,
                output_tokens=completion_tokens
            )
            
            # Update persona usage if persona is provided
            if persona_type:
                self._update_persona_usage(
                    user_id=user_id,
                    persona_type=persona_type,
                    input_tokens=prompt_tokens,
                    output_tokens=completion_tokens
                )
        
        return log
    
    def _get_current_year_month(self) -> str:
        """Get current year-month string in format 'YYYY-MM'."""
        return date.today().strftime("%Y-%m")
    
    def _update_monthly_usage(
        self,
        user_id: int,
        input_tokens: int,
        output_tokens: int
    ) -> None:
        """
        Update monthly usage statistics for a user.
        Creates a new record if one doesn't exist for the current month.
        """
        year_month = self._get_current_year_month()
        
        usage = self.db.query(AIUsageMonthly).filter(
            AIUsageMonthly.user_id == user_id,
            AIUsageMonthly.year_month == year_month
        ).first()
        
        if usage is None:
            usage = AIUsageMonthly(
                user_id=user_id,
                year_month=year_month,
                total_calls=1,
                tokens_input=input_tokens,
                tokens_output=output_tokens
            )
            self.db.add(usage)
        else:
            usage.total_calls += 1
            usage.tokens_input += input_tokens
            usage.tokens_output += output_tokens
            usage.updated_at = datetime.utcnow()
        
        self.db.commit()
    
    def _update_persona_usage(
        self,
        user_id: int,
        persona_type: str,
        input_tokens: int,
        output_tokens: int
    ) -> None:
        """
        Update monthly persona usage statistics for a user.
        Creates a new record if one doesn't exist for the current month and persona.
        """
        year_month = self._get_current_year_month()
        
        usage = self.db.query(AIPersonaUsageMonthly).filter(
            AIPersonaUsageMonthly.user_id == user_id,
            AIPersonaUsageMonthly.persona_type == persona_type,
            AIPersonaUsageMonthly.year_month == year_month
        ).first()
        
        if usage is None:
            usage = AIPersonaUsageMonthly(
                user_id=user_id,
                persona_type=persona_type,
                year_month=year_month,
                usage_count=1,
                tokens_input=input_tokens,
                tokens_output=output_tokens
            )
            self.db.add(usage)
        else:
            usage.usage_count += 1
            usage.tokens_input += input_tokens
            usage.tokens_output += output_tokens
            usage.updated_at = datetime.utcnow()
        
        self.db.commit()
    
    def get_remaining_quota(self, user: User) -> dict:
        """
        Get remaining quota for user (monthly).
        
        Returns:
            Dict with remaining calls and tokens
        """
        today = date.today()
        
        # Pro users have unlimited quota
        if user.is_pro:
            return {
                "calls_remaining": 999999,
                "calls_limit": 999999,
                "tokens_remaining": 999999,
                "tokens_limit": 999999,
                "date": str(today),
                "is_pro": True
            }
        
        monthly_usage = self.get_monthly_usage(user.id)
        call_limit = settings.ai_monthly_call_limit_free
        token_limit = settings.ai_monthly_tokens_limit_free
        
        return {
            "calls_remaining": max(0, call_limit - monthly_usage["calls_used"]),
            "calls_limit": call_limit,
            "tokens_remaining": max(0, token_limit - (monthly_usage["tokens_input"] + monthly_usage["tokens_output"])),
            "tokens_limit": token_limit,
            "date": str(today),
            "is_pro": False
        }
    
    def get_current_usage(self, user: User) -> Optional[dict]:
        """
        Get current monthly usage for user.
        
        Args:
            user: User instance
        
        Returns:
            Dict with usage info or None
        """
        today = date.today()
        
        # Pro users have unlimited
        if user.is_pro:
            return {
                "calls_used": 0,
                "calls_limit": 999999,
                "date": str(today)
            }
        
        monthly_usage = self.get_monthly_usage(user.id)
        calls_limit = settings.ai_monthly_call_limit_free
        
        return {
            "calls_used": monthly_usage["calls_used"],
            "calls_limit": calls_limit,
            "date": str(today)
        }
