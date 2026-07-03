"""Persistent public/internal knowledge base models for Jojo RAG."""
from datetime import datetime

from sqlalchemy import Column, DateTime, Float, ForeignKey, Index, Integer, JSON, String, Text, UniqueConstraint

from app.database import Base


class KnowledgeSource(Base):
    """A curated, uploaded, crawled, or generated source collection."""

    __tablename__ = "knowledge_sources"

    id = Column(String(80), primary_key=True)
    source_type = Column(String(64), nullable=False, default="curated")
    category = Column(String(64), nullable=False, index=True)
    name = Column(String(255), nullable=False)
    description = Column(Text, nullable=True)
    source_uri = Column(String(512), nullable=True)
    visibility = Column(String(32), nullable=False, default="internal")
    status = Column(String(32), nullable=False, default="active")
    owner = Column(String(80), nullable=True)
    metadata_json = Column(JSON, nullable=True)
    created_at = Column(DateTime, nullable=False, default=datetime.utcnow)
    updated_at = Column(DateTime, nullable=False, default=datetime.utcnow, onupdate=datetime.utcnow)

    __table_args__ = (
        Index("idx_knowledge_sources_category_status", "category", "status"),
    )


class KnowledgeDocument(Base):
    """Logical document that can be split into searchable chunks."""

    __tablename__ = "knowledge_documents"

    id = Column(String(96), primary_key=True)
    source_id = Column(String(80), ForeignKey("knowledge_sources.id"), nullable=False, index=True)
    knowledge_type = Column(String(64), nullable=False, index=True)
    document_type = Column(String(64), nullable=False, default="guide")
    title = Column(String(255), nullable=False)
    summary = Column(Text, nullable=True)
    language = Column(String(16), nullable=False, default="zh-CN")
    version = Column(String(32), nullable=False, default="v1")
    visibility = Column(String(32), nullable=False, default="internal")
    review_status = Column(String(32), nullable=False, default="approved")
    quality_score = Column(Float, nullable=False, default=0.8)
    content_hash = Column(String(80), nullable=False)
    metadata_json = Column(JSON, nullable=True)
    created_at = Column(DateTime, nullable=False, default=datetime.utcnow)
    updated_at = Column(DateTime, nullable=False, default=datetime.utcnow, onupdate=datetime.utcnow)

    __table_args__ = (
        UniqueConstraint("source_id", "title", "version", name="uq_knowledge_documents_source_title_version"),
        Index("idx_knowledge_documents_type_status", "knowledge_type", "review_status"),
    )


class KnowledgeChunk(Base):
    """Retrievable chunk used by Jojo RAG."""

    __tablename__ = "knowledge_chunks"

    id = Column(String(112), primary_key=True)
    document_id = Column(String(96), ForeignKey("knowledge_documents.id"), nullable=False, index=True)
    source_id = Column(String(80), ForeignKey("knowledge_sources.id"), nullable=False, index=True)
    knowledge_type = Column(String(64), nullable=False, index=True)
    title = Column(String(255), nullable=False)
    content = Column(Text, nullable=False)
    chunk_index = Column(Integer, nullable=False, default=0)
    keywords = Column(JSON, nullable=True)
    embedding = Column(JSON, nullable=True)
    embedding_backend = Column(String(64), nullable=False, default="hash_fallback")
    visibility = Column(String(32), nullable=False, default="internal")
    review_status = Column(String(32), nullable=False, default="approved")
    status = Column(String(32), nullable=False, default="active")
    quality_score = Column(Float, nullable=False, default=0.8)
    content_hash = Column(String(80), nullable=False)
    metadata_json = Column(JSON, nullable=True)
    created_at = Column(DateTime, nullable=False, default=datetime.utcnow)
    updated_at = Column(DateTime, nullable=False, default=datetime.utcnow, onupdate=datetime.utcnow)

    __table_args__ = (
        UniqueConstraint("document_id", "chunk_index", name="uq_knowledge_chunks_document_index"),
        Index("idx_knowledge_chunks_type_status", "knowledge_type", "status", "review_status"),
        Index("idx_knowledge_chunks_visibility_status", "visibility", "status"),
    )
