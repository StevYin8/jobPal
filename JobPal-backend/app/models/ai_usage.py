"""
AI usage tracking models for rate limiting and logging.
"""
from datetime import datetime, date
from sqlalchemy import Column, BigInteger, Integer, String, DateTime, Date, Text, ForeignKey, UniqueConstraint, Index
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
