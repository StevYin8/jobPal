"""
AI usage tracking models for rate limiting and logging.
"""
from datetime import datetime, date
from sqlalchemy import Column, BigInteger, Integer, String, DateTime, Date, Text, ForeignKey, UniqueConstraint, Index, Numeric, Boolean
from app.database import Base


class AIUsageDaily(Base):
    """
    Daily AI usage statistics per user.
    Used for rate limiting and usage tracking.
    """
    __tablename__ = "ai_usage_daily"
    
    id = Column(BigInteger, primary_key=True, autoincrement=True)
    user_id = Column(BigInteger, ForeignKey("users.id"), nullable=False)
    date = Column(Date, nullable=False)
    calls_used = Column(Integer, nullable=False, default=0)
    tokens_input = Column(Integer, nullable=False, default=0)
    tokens_output = Column(Integer, nullable=False, default=0)
    created_at = Column(DateTime, nullable=False, default=datetime.utcnow)
    updated_at = Column(DateTime, nullable=False, default=datetime.utcnow, onupdate=datetime.utcnow)
    
    __table_args__ = (
        UniqueConstraint("user_id", "date", name="uniq_user_date"),
        Index("idx_ai_usage_user_date", "user_id", "date"),
    )
    
    def __repr__(self):
        return f"<AIUsageDaily(user_id={self.user_id}, date={self.date}, calls={self.calls_used})>"
    
    @property
    def total_tokens(self) -> int:
        """Total tokens used (input + output)."""
        return self.tokens_input + self.tokens_output


class AILog(Base):
    """
    Individual AI call logs for debugging and analysis.
    """
    __tablename__ = "ai_logs"
    
    id = Column(BigInteger, primary_key=True, autoincrement=True)
    user_id = Column(BigInteger, ForeignKey("users.id"), nullable=False)
    task_type = Column(String(64), nullable=False)  # 'resume_optimize', 'jd_match', 'jd_parse', 'interview_parse'
    persona_type = Column(String(32), nullable=True)  # 'ice_queen', 'sweet_girl', 'consultant_pro', etc.
    model_name = Column(String(64), nullable=False)  # e.g., 'qwen-flash'
    prompt_tokens = Column(Integer, nullable=False, default=0)
    completion_tokens = Column(Integer, nullable=False, default=0)
    total_tokens = Column(Integer, nullable=False, default=0)
    status = Column(String(32), nullable=False)  # 'success', 'rate_limited', 'error'
    error_code = Column(String(64), nullable=True)
    error_message = Column(Text, nullable=True)
    created_at = Column(DateTime, nullable=False, default=datetime.utcnow)
    
    __table_args__ = (
        Index("idx_ai_logs_user_id", "user_id"),
        Index("idx_ai_logs_created_at", "created_at"),
        Index("idx_ai_logs_task_type", "task_type"),
    )
    
    def __repr__(self):
        return f"<AILog(id={self.id}, task_type={self.task_type}, status={self.status})>"


class AIUsageMonthly(Base):
    """
    Monthly AI usage statistics per user.
    Aggregated from daily usage for quick monthly queries.
    Includes cost tracking for risk control.
    """
    __tablename__ = "ai_usage_monthly"
    
    id = Column(BigInteger, primary_key=True, autoincrement=True)
    user_id = Column(BigInteger, ForeignKey("users.id"), nullable=False)
    year_month = Column(String(7), nullable=False)  # Format: "2024-12"
    
    total_calls = Column(Integer, nullable=False, default=0)
    tokens_input = Column(Integer, nullable=False, default=0)
    tokens_output = Column(Integer, nullable=False, default=0)
    total_cost = Column(Numeric(10, 6), nullable=False, default=0)  # 累计成本（元），精确到10^-6
    
    created_at = Column(DateTime, nullable=False, default=datetime.utcnow)
    updated_at = Column(DateTime, nullable=False, default=datetime.utcnow, onupdate=datetime.utcnow)
    
    __table_args__ = (
        UniqueConstraint("user_id", "year_month", name="uniq_user_month"),
        Index("idx_usage_monthly_user", "user_id"),
        Index("idx_usage_monthly_year_month", "year_month"),
    )
    
    def __repr__(self):
        return f"<AIUsageMonthly(user_id={self.user_id}, year_month={self.year_month}, calls={self.total_calls})>"
    
    @property
    def total_tokens(self) -> int:
        """Total tokens used (input + output)."""
        return self.tokens_input + self.tokens_output


class AIPersonaUsageMonthly(Base):
    """
    Monthly persona usage statistics per user.
    Tracks which AI personas each user prefers.
    """
    __tablename__ = "ai_persona_usage_monthly"
    
    id = Column(BigInteger, primary_key=True, autoincrement=True)
    user_id = Column(BigInteger, ForeignKey("users.id"), nullable=False)
    persona_type = Column(String(32), nullable=False)  # 'ice_queen', 'sweet_girl', 'consultant_pro', etc.
    year_month = Column(String(7), nullable=False)  # Format: "2024-12"
    
    usage_count = Column(Integer, nullable=False, default=0)
    tokens_input = Column(Integer, nullable=False, default=0)
    tokens_output = Column(Integer, nullable=False, default=0)
    
    created_at = Column(DateTime, nullable=False, default=datetime.utcnow)
    updated_at = Column(DateTime, nullable=False, default=datetime.utcnow, onupdate=datetime.utcnow)
    
    __table_args__ = (
        UniqueConstraint("user_id", "persona_type", "year_month", name="uniq_user_persona_month"),
        Index("idx_persona_usage_user", "user_id"),
        Index("idx_persona_usage_persona", "persona_type"),
        Index("idx_persona_usage_year_month", "year_month"),
    )
    
    def __repr__(self):
        return f"<AIPersonaUsageMonthly(user_id={self.user_id}, persona={self.persona_type}, year_month={self.year_month})>"
    
    @property
    def total_tokens(self) -> int:
        """Total tokens used (input + output)."""
        return self.tokens_input + self.tokens_output


class AIModelPricing(Base):
    """
    AI model pricing configuration.
    Stores pricing per million tokens for different models.
    """
    __tablename__ = "ai_model_pricing"
    
    id = Column(BigInteger, primary_key=True, autoincrement=True)
    model_code = Column(String(64), nullable=False, unique=True)  # 'qwen-flash', 'qwen-flash'
    model_name = Column(String(128), nullable=True)  # 显示名称，如 '通义千问3-Max'
    provider = Column(String(32), nullable=False, default="dashscope")  # 供应商
    
    # 价格：元/百万Token (使用 Numeric 精确存储小数)
    input_price = Column(Numeric(10, 4), nullable=False)  # 输入价格
    output_price = Column(Numeric(10, 4), nullable=False)  # 输出价格
    
    # 可选：缓存命中价格
    input_cache_hit_price = Column(Numeric(10, 4), nullable=True)
    
    # 可选：批量推理价格
    input_batch_price = Column(Numeric(10, 4), nullable=True)
    output_batch_price = Column(Numeric(10, 4), nullable=True)
    
    # 输入长度限制 (如 32000, 128000)
    max_input_tokens = Column(Integer, nullable=True)
    
    is_active = Column(Boolean, nullable=False, default=True)
    notes = Column(Text, nullable=True)  # 备注
    
    created_at = Column(DateTime, nullable=False, default=datetime.utcnow)
    updated_at = Column(DateTime, nullable=False, default=datetime.utcnow, onupdate=datetime.utcnow)
    
    __table_args__ = (
        Index("idx_model_pricing_code", "model_code"),
        Index("idx_model_pricing_provider", "provider"),
    )
    
    def __repr__(self):
        return f"<AIModelPricing(model_code={self.model_code}, input={self.input_price}, output={self.output_price})>"
    
    def calculate_cost(self, input_tokens: int, output_tokens: int) -> float:
        """
        Calculate cost for given token usage.
        
        Args:
            input_tokens: Number of input tokens
            output_tokens: Number of output tokens
        
        Returns:
            Total cost in CNY (元)
        """
        input_cost = (input_tokens / 1_000_000) * float(self.input_price)
        output_cost = (output_tokens / 1_000_000) * float(self.output_price)
        return input_cost + output_cost
