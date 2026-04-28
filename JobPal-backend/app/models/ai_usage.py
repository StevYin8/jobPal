"""
AI usage tracking models for rate limiting and logging.

精简后只保留两张表：
- AILog: 详细调用日志（调试/审计）
- AIUsageMonthly: 月度统计（限流）
"""
from datetime import datetime, date
from sqlalchemy import Column, BigInteger, Integer, String, DateTime, Text, ForeignKey, UniqueConstraint, Index, Numeric
from app.database import Base


class AILog(Base):
    """
    Individual AI call logs for debugging and analysis.
    """
    __tablename__ = "ai_logs"
    
    id = Column(BigInteger, primary_key=True, autoincrement=True)
    user_id = Column(BigInteger, ForeignKey("users.id"), nullable=False)
    task_type = Column(String(64), nullable=False)  # 'resume_optimize', 'jd_match', 'jd_parse', 'interview_parse'
    persona_type = Column(String(32), nullable=True)  # 'ice_queen', 'sweet_girl', 'consultant_pro', etc.
    model_name = Column(String(64), nullable=False)  # e.g., 'qwen3.6-plus'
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
