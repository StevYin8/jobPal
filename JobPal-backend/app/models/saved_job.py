"""
SavedJob model for storing user's saved/favorited job listings.
"""
from datetime import datetime
from sqlalchemy import Column, BigInteger, DateTime, Index, UniqueConstraint
from sqlalchemy.sql import func
from app.database import Base


class SavedJob(Base):
    """
    Saved jobs table for storing user's favorited job listings.
    Links users to jobs they want to save for later.
    """
    __tablename__ = "saved_jobs"

    id = Column(BigInteger, primary_key=True, autoincrement=True)
    
    # Foreign keys (not using ForeignKey constraint for flexibility)
    user_id = Column(BigInteger, nullable=False, index=True, comment="用户ID")
    job_id = Column(BigInteger, nullable=False, index=True, comment="职位ID")
    
    # Timestamps
    created_at = Column(DateTime(timezone=True), server_default=func.now(), comment="收藏时间")

    __table_args__ = (
        # Ensure one user can only save a job once
        UniqueConstraint('user_id', 'job_id', name='uq_user_job'),
        # Index for efficient queries
        Index('idx_saved_jobs_user', 'user_id'),
        Index('idx_saved_jobs_job', 'job_id'),
        Index('idx_saved_jobs_created', 'created_at'),
    )

    def __repr__(self):
        return f"<SavedJob(id={self.id}, user_id={self.user_id}, job_id={self.job_id})>"
