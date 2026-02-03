"""
Rate limiting service for AI usage with cost-based risk control.

风控机制：
1. 调用次数限制 - 防止高频滥用
2. Token总量限制 - 防止单次大量消耗
3. 成本限制（核心）- 防止超额成本，确保不亏损

两者任一触发即限流，Pro用户也有上限保护
"""
from datetime import datetime, date
from decimal import Decimal
from typing import Optional
from sqlalchemy.orm import Session
from loguru import logger
from app.models.user import User
from app.models.ai_usage import AILog, AIUsageMonthly
from app.config import get_settings

settings = get_settings()


class RateLimitExceeded(Exception):
    """Exception raised when rate limit is exceeded."""
    
    def __init__(self, message: str, limit_type: str, current: float, limit: float):
        self.message = message
        self.limit_type = limit_type  # 'calls', 'tokens', or 'cost'
        self.current = current
        self.limit = limit
        super().__init__(message)


class RateLimiter:
    """Service for rate limiting AI usage (按月统计)."""
    
    def __init__(self, db: Session):
        self.db = db
    
    def get_monthly_usage(self, user_id: int) -> dict:
        """
        Get aggregated monthly usage for user.
        
        Args:
            user_id: User database ID
        
        Returns:
            Dict with monthly calls_used, tokens, and cost
        """
        year_month = self._get_current_year_month()
        
        # 优先从月度统计表获取（包含成本信息）
        monthly_record = self.db.query(AIUsageMonthly).filter(
            AIUsageMonthly.user_id == user_id,
            AIUsageMonthly.year_month == year_month
        ).first()
        
        if monthly_record:
            return {
                "calls_used": monthly_record.total_calls,
                "tokens_input": monthly_record.tokens_input,
                "tokens_output": monthly_record.tokens_output,
                "total_cost": float(monthly_record.total_cost) if monthly_record.total_cost else 0.0
            }
        
        return {
            "calls_used": 0,
            "tokens_input": 0,
            "tokens_output": 0,
            "total_cost": 0.0
        }
    
    def check_limit(self, user: User) -> None:
        """
        Check if user has exceeded their monthly limit.
        
        风控检查顺序：
        1. 成本检查 - 防止超额支出
        2. 调用次数检查 - 免费用户 15 次/月，Pro 用户高上限
        
        Args:
            user: User instance
        
        Raises:
            RateLimitExceeded: If any limit is exceeded
        """
        monthly_usage = self.get_monthly_usage(user.id)
        
        # 根据用户类型获取对应的限制
        if user.is_pro:
            call_limit = settings.ai_monthly_call_limit_pro
            cost_limit = settings.ai_monthly_cost_limit_pro
        else:
            call_limit = settings.ai_monthly_call_limit_free
            cost_limit = settings.ai_monthly_cost_limit_free
        
        # 1. 成本检查
        current_cost = monthly_usage.get("total_cost", 0.0)
        if current_cost >= cost_limit:
            logger.warning(f"User {user.id} exceeded cost limit: {current_cost:.4f} >= {cost_limit}")
            raise RateLimitExceeded(
                message="Monthly AI cost limit reached",
                limit_type="cost",
                current=current_cost,
                limit=cost_limit
            )
        
        # 2. 调用次数检查
        if monthly_usage["calls_used"] >= call_limit:
            logger.warning(f"User {user.id} exceeded call limit: {monthly_usage['calls_used']} >= {call_limit}")
            raise RateLimitExceeded(
                message="Monthly AI call limit reached",
                limit_type="calls",
                current=monthly_usage["calls_used"],
                limit=call_limit
            )
        
        # 不再按 token 做限制，返回即可
        return None
    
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
        Create a log entry for an AI call and update monthly statistics (including cost).
        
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
        # 计算本次调用成本
        cost = 0.0
        if status == "success":
            cost = self.calculate_cost(model_name, prompt_tokens, completion_tokens)
        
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
        
        # Update monthly statistics for successful calls (including cost)
        if status == "success":
            self._update_monthly_usage(
                user_id=user_id,
                input_tokens=prompt_tokens,
                output_tokens=completion_tokens,
                cost=cost
            )
            
            # Update persona usage if persona is provided
            if persona_type:
                self._update_persona_usage(
                    user_id=user_id,
                    persona_type=persona_type,
                    input_tokens=prompt_tokens,
                    output_tokens=completion_tokens
                )
            
            logger.debug(f"AI call logged: user={user_id}, task={task_type}, tokens={prompt_tokens}+{completion_tokens}, cost={cost:.6f}")
        
        return log
    
    def _get_current_year_month(self) -> str:
        """Get current year-month string in format 'YYYY-MM'."""
        return date.today().strftime("%Y-%m")
    
    def get_model_pricing(self, model_code: str) -> Optional[AIModelPricing]:
        """
        Get pricing info for a model.
        
        Args:
            model_code: Model code (e.g., 'qwen3-flash')
        
        Returns:
            AIModelPricing record or None
        """
        return self.db.query(AIModelPricing).filter(
            AIModelPricing.model_code == model_code,
            AIModelPricing.is_active == True
        ).first()
    
    def calculate_cost(self, model_code: str, input_tokens: int, output_tokens: int) -> float:
        """
        Calculate cost for an AI call based on config settings.
        
        Args:
            model_code: Model code (e.g., 'qwen3-flash')
            input_tokens: Number of input tokens
            output_tokens: Number of output tokens
        
        Returns:
            Cost in CNY (元)
        """
        pricing_cfg = settings.ai_model_pricing.get(model_code) or settings.ai_model_pricing.get(settings.ai_model_name)
        
        if pricing_cfg:
            input_price = float(pricing_cfg.get("input", 0))
            output_price = float(pricing_cfg.get("output", 0))
        else:
            # 默认定价（保守估计，使用较高价格）
            input_price = 1.0
            output_price = 3.0
            logger.warning(f"Model pricing not found for '{model_code}', using default pricing")
        
        input_cost = (input_tokens / 1_000_000) * input_price
        output_cost = (output_tokens / 1_000_000) * output_price
        return input_cost + output_cost
    
    def _update_monthly_usage(
        self,
        user_id: int,
        input_tokens: int,
        output_tokens: int,
        cost: float = 0.0
    ) -> None:
        """
        Update monthly usage statistics for a user.
        Creates a new record if one doesn't exist for the current month.
        
        Args:
            user_id: User database ID
            input_tokens: Number of input tokens
            output_tokens: Number of output tokens
            cost: Cost for this call (元)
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
                tokens_output=output_tokens,
                total_cost=Decimal(str(cost))
            )
            self.db.add(usage)
        else:
            usage.total_calls += 1
            usage.tokens_input += input_tokens
            usage.tokens_output += output_tokens
            usage.total_cost = Decimal(str(float(usage.total_cost) + cost))
            usage.updated_at = datetime.utcnow()
        
        self.db.commit()
        
        # 记录成本日志
        logger.info(f"User {user_id} monthly usage updated: calls={usage.total_calls}, cost={float(usage.total_cost):.6f}")
    
    # 已不再按 persona 维度做统计，保留接口占位，避免旧代码引用报错
    def _update_persona_usage(
        self,
        user_id: int,
        persona_type: str,
        input_tokens: int,
        output_tokens: int
    ) -> None:
        return None
    
    def get_remaining_quota(self, user: User) -> dict:
        """
        Get remaining quota for user (monthly).
        
        Returns:
            Dict with remaining calls, tokens, and cost
        """
        today = date.today()
        monthly_usage = self.get_monthly_usage(user.id)
        
        # 根据用户类型设置限制
        if user.is_pro:
            call_limit = settings.ai_monthly_call_limit_pro
            cost_limit = settings.ai_monthly_cost_limit_pro
        else:
            call_limit = settings.ai_monthly_call_limit_free
            cost_limit = settings.ai_monthly_cost_limit_free
        
        current_cost = monthly_usage.get("total_cost", 0.0)
        
        return {
            "calls_remaining": max(0, call_limit - monthly_usage["calls_used"]),
            "calls_limit": call_limit,
            # token 不再限制，这里统一返回 0 以兼容旧字段
            "tokens_remaining": 0,
            "tokens_limit": 0,
            "cost_remaining": round(max(0, cost_limit - current_cost), 4),
            "cost_limit": cost_limit,
            "cost_used": round(current_cost, 4),
            "date": str(today),
            "is_pro": user.is_pro or False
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
