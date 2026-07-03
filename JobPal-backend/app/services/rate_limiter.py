"""
Rate limiting service for AI usage with cost-based risk control.

风控机制：
1. 调用次数限制 - 防止高频滥用
2. 成本限制（核心）- 防止超额成本，确保不亏损
3. 静默降级 - Pro 用户超过阈值自动切换便宜模型，不中断服务

两者任一触发即限流，Pro用户也有上限保护
"""
from datetime import datetime, date, timedelta
from decimal import Decimal
from typing import Optional, Tuple
from sqlalchemy.orm import Session
from sqlalchemy import func
from loguru import logger
from app.models.user import User
from app.models.ai_usage import AILog, AIUsageMonthly
from app.config import get_settings
from app.services.membership_policy import is_user_pro

settings = get_settings()


CHAT_MODEL_TASK_TYPES = {
    "chat",
    "general",
    "add_job",
    "add_interview",
    "job_analysis",
    "interview_prep",
    "interview_summary",
    "offer_compare",
}


class RateLimitExceeded(Exception):
    """Exception raised when rate limit is exceeded."""
    
    def __init__(self, message: str, limit_type: str = "unknown", current: float = 0, limit: float = 0):
        self.message = message
        self.limit_type = limit_type  # 'calls', 'tokens', 'cost', or 'rate'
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
        if is_user_pro(user):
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
        
        return None
    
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
            logger.debug(f"AI call logged: user={user_id}, task={task_type}, tokens={prompt_tokens}+{completion_tokens}, cost={cost:.6f}")
        
        return log
    
    def _get_current_year_month(self) -> str:
        """Get current year-month string in format 'YYYY-MM'."""
        return date.today().strftime("%Y-%m")
    
    def calculate_cost(self, model_code: str, input_tokens: int, output_tokens: int) -> float:
        """
        Calculate cost for an AI call based on config settings.
        
        Args:
            model_code: Model code (e.g., 'qwen3.6-plus')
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
        logger.info(f"User {user_id} monthly usage updated: calls={usage.total_calls}, cost={float(usage.total_cost):.6f}")
    
    def get_remaining_quota(self, user: User) -> dict:
        """
        Get remaining quota for user (monthly).
        
        Returns:
            Dict with remaining calls, tokens, and cost
        """
        today = date.today()
        monthly_usage = self.get_monthly_usage(user.id)
        
        # 根据用户类型设置限制
        user_is_pro = is_user_pro(user)
        if user_is_pro:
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
            "is_pro": user_is_pro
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
        if is_user_pro(user):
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
    
    # ============ Pro 用户静默降级逻辑 ============
    
    def get_daily_cost(self, user_id: int) -> float:
        """
        获取用户今日的 AI 调用成本
        
        Args:
            user_id: 用户 ID
        
        Returns:
            今日成本（元）
        """
        today_start = datetime.combine(date.today(), datetime.min.time())
        
        # 从 ai_logs 表统计今日成本
        result = self.db.query(
            func.sum(
                # 根据模型和 token 数计算成本
                # 简化处理：直接查询 token 数，在内存中计算成本
                AILog.prompt_tokens + AILog.completion_tokens
            ).label('total_tokens'),
            AILog.model_name
        ).filter(
            AILog.user_id == user_id,
            AILog.created_at >= today_start,
            AILog.status == "success"
        ).group_by(AILog.model_name).all()
        
        total_cost = 0.0
        for row in result:
            if row.total_tokens and row.model_name:
                # 使用 calculate_cost 计算
                # 简化：假设 input:output = 3:1
                # total_tokens 可能是 Decimal，统一转为 int，避免 Decimal * float 异常
                tokens = int(row.total_tokens or 0)
                input_tokens = (tokens * 3) // 4
                output_tokens = tokens - input_tokens
                total_cost += self.calculate_cost(row.model_name, input_tokens, output_tokens)
        
        return total_cost
    
    def get_requests_per_minute(self, user_id: int) -> int:
        """
        获取用户过去 1 分钟内的请求数
        
        Args:
            user_id: 用户 ID
        
        Returns:
            过去 1 分钟的请求数
        """
        one_minute_ago = datetime.utcnow() - timedelta(minutes=1)
        
        count = self.db.query(func.count(AILog.id)).filter(
            AILog.user_id == user_id,
            AILog.created_at >= one_minute_ago
        ).scalar() or 0
        
        return count
    
    def select_model_for_user(
        self,
        user: User,
        task_type: str = "chat",
        input_tokens: int = 0
    ) -> Tuple[str, bool]:
        """
        为用户智能选择 AI 模型（静默降级，用户无感知）
        
        Args:
            user: 用户对象
            task_type: 任务类型（chat, resume_optimize, jd_match 等）
            input_tokens: 预估的输入 token 数
        
        Returns:
            Tuple[model_name, is_blocked]
            - model_name: 选择的模型名称
            - is_blocked: 是否被阻止（只有疑似攻击时才为 True）
        
        降级策略（Pro 用户）：
        1. 正常情况 → qwen3.6-max-preview
        2. 月成本 > 80% 或 日成本 > 2元 或 频率 > 10次/分 → qwen3.6-plus
        3. 月成本 > 150% 或 日成本 > 5元 或 频率 > 20次/分 → qwen3.6-plus
        4. 频率 > 30次/分 → 阻止（疑似攻击）
        """
        # 免费用户始终使用默认模型
        if not is_user_pro(user):
            return settings.ai_model_name, False

        # 普通 AI Chat 优先低延迟：Pro 用户也使用 qwen3.6-plus，不走 max-preview。
        # 简历优化等强模型场景走独立接口和配置，不依赖 /api/ai/chat 的普通对话路由。
        if task_type in CHAT_MODEL_TASK_TYPES:
            rpm = self.get_requests_per_minute(user.id)
            if rpm >= settings.pro_rate_tier_block:
                logger.warning(f"Pro user {user.id} blocked: {rpm} requests/min (limit: {settings.pro_rate_tier_block})")
                return settings.ai_model_pro_budget, True
            return settings.ai_chat_model, False
        
        # ===== Pro 用户降级逻辑 =====
        
        # 1. 频率检查（最高优先级，防止攻击）
        rpm = self.get_requests_per_minute(user.id)
        
        if rpm >= settings.pro_rate_tier_block:
            # 疑似攻击，阻止请求
            logger.warning(f"Pro user {user.id} blocked: {rpm} requests/min (limit: {settings.pro_rate_tier_block})")
            return settings.ai_model_pro_budget, True
        
        if rpm >= settings.pro_rate_tier_flash:
            logger.info(f"Pro user {user.id} degraded to flash: {rpm} requests/min")
            return settings.ai_model_pro_budget, False
        
        if rpm >= settings.pro_rate_tier_plus:
            logger.info(f"Pro user {user.id} degraded to plus: {rpm} requests/min")
            return settings.ai_model_pro_fallback, False
        
        # 2. 日成本检查
        daily_cost = self.get_daily_cost(user.id)
        
        if daily_cost >= settings.pro_daily_cost_tier_flash:
            logger.info(f"Pro user {user.id} degraded to flash: daily cost {daily_cost:.4f}")
            return settings.ai_model_pro_budget, False
        
        if daily_cost >= settings.pro_daily_cost_tier_plus:
            logger.info(f"Pro user {user.id} degraded to plus: daily cost {daily_cost:.4f}")
            return settings.ai_model_pro_fallback, False
        
        # 3. 月成本检查
        monthly_usage = self.get_monthly_usage(user.id)
        monthly_cost = monthly_usage.get("total_cost", 0.0)
        cost_limit = settings.ai_monthly_cost_limit_pro
        cost_ratio = monthly_cost / cost_limit if cost_limit > 0 else 0
        
        if cost_ratio >= settings.pro_cost_tier_plus:
            logger.info(f"Pro user {user.id} degraded to flash: monthly cost ratio {cost_ratio:.2%}")
            return settings.ai_model_pro_budget, False
        
        if cost_ratio >= settings.pro_cost_tier_max:
            logger.info(f"Pro user {user.id} degraded to plus: monthly cost ratio {cost_ratio:.2%}")
            return settings.ai_model_pro_fallback, False
        
        # 4. 正常情况，使用主模型
        return settings.ai_model_pro_primary, False
