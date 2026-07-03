"""Add Jojo RAG knowledge base tables.

Revision ID: 20260703_000002
Revises: 20260703_000001
Create Date: 2026-07-03
"""
from __future__ import annotations

from alembic import op
import sqlalchemy as sa


revision = "20260703_000002"
down_revision = "20260703_000001"
branch_labels = None
depends_on = None


def upgrade() -> None:
    bind = op.get_bind()
    inspector = sa.inspect(bind)

    if not inspector.has_table("knowledge_sources"):
        op.create_table(
            "knowledge_sources",
            sa.Column("id", sa.String(length=80), nullable=False),
            sa.Column("source_type", sa.String(length=64), nullable=False, server_default="curated"),
            sa.Column("category", sa.String(length=64), nullable=False),
            sa.Column("name", sa.String(length=255), nullable=False),
            sa.Column("description", sa.Text(), nullable=True),
            sa.Column("source_uri", sa.String(length=512), nullable=True),
            sa.Column("visibility", sa.String(length=32), nullable=False, server_default="internal"),
            sa.Column("status", sa.String(length=32), nullable=False, server_default="active"),
            sa.Column("owner", sa.String(length=80), nullable=True),
            sa.Column("metadata_json", sa.JSON(), nullable=True),
            sa.Column("created_at", sa.DateTime(), nullable=False),
            sa.Column("updated_at", sa.DateTime(), nullable=False),
            sa.PrimaryKeyConstraint("id"),
        )
        op.create_index("ix_knowledge_sources_category", "knowledge_sources", ["category"], unique=False)
        op.create_index(
            "idx_knowledge_sources_category_status",
            "knowledge_sources",
            ["category", "status"],
            unique=False,
        )

    if not inspector.has_table("knowledge_documents"):
        op.create_table(
            "knowledge_documents",
            sa.Column("id", sa.String(length=96), nullable=False),
            sa.Column("source_id", sa.String(length=80), nullable=False),
            sa.Column("knowledge_type", sa.String(length=64), nullable=False),
            sa.Column("document_type", sa.String(length=64), nullable=False, server_default="guide"),
            sa.Column("title", sa.String(length=255), nullable=False),
            sa.Column("summary", sa.Text(), nullable=True),
            sa.Column("language", sa.String(length=16), nullable=False, server_default="zh-CN"),
            sa.Column("version", sa.String(length=32), nullable=False, server_default="v1"),
            sa.Column("visibility", sa.String(length=32), nullable=False, server_default="internal"),
            sa.Column("review_status", sa.String(length=32), nullable=False, server_default="approved"),
            sa.Column("quality_score", sa.Float(), nullable=False, server_default="0.8"),
            sa.Column("content_hash", sa.String(length=80), nullable=False),
            sa.Column("metadata_json", sa.JSON(), nullable=True),
            sa.Column("created_at", sa.DateTime(), nullable=False),
            sa.Column("updated_at", sa.DateTime(), nullable=False),
            sa.ForeignKeyConstraint(["source_id"], ["knowledge_sources.id"]),
            sa.PrimaryKeyConstraint("id"),
            sa.UniqueConstraint("source_id", "title", "version", name="uq_knowledge_documents_source_title_version"),
        )
        op.create_index("ix_knowledge_documents_source_id", "knowledge_documents", ["source_id"], unique=False)
        op.create_index("ix_knowledge_documents_knowledge_type", "knowledge_documents", ["knowledge_type"], unique=False)
        op.create_index(
            "idx_knowledge_documents_type_status",
            "knowledge_documents",
            ["knowledge_type", "review_status"],
            unique=False,
        )

    if not inspector.has_table("knowledge_chunks"):
        op.create_table(
            "knowledge_chunks",
            sa.Column("id", sa.String(length=112), nullable=False),
            sa.Column("document_id", sa.String(length=96), nullable=False),
            sa.Column("source_id", sa.String(length=80), nullable=False),
            sa.Column("knowledge_type", sa.String(length=64), nullable=False),
            sa.Column("title", sa.String(length=255), nullable=False),
            sa.Column("content", sa.Text(), nullable=False),
            sa.Column("chunk_index", sa.Integer(), nullable=False, server_default="0"),
            sa.Column("keywords", sa.JSON(), nullable=True),
            sa.Column("embedding", sa.JSON(), nullable=True),
            sa.Column("embedding_backend", sa.String(length=64), nullable=False, server_default="hash_fallback"),
            sa.Column("visibility", sa.String(length=32), nullable=False, server_default="internal"),
            sa.Column("review_status", sa.String(length=32), nullable=False, server_default="approved"),
            sa.Column("status", sa.String(length=32), nullable=False, server_default="active"),
            sa.Column("quality_score", sa.Float(), nullable=False, server_default="0.8"),
            sa.Column("content_hash", sa.String(length=80), nullable=False),
            sa.Column("metadata_json", sa.JSON(), nullable=True),
            sa.Column("created_at", sa.DateTime(), nullable=False),
            sa.Column("updated_at", sa.DateTime(), nullable=False),
            sa.ForeignKeyConstraint(["document_id"], ["knowledge_documents.id"]),
            sa.ForeignKeyConstraint(["source_id"], ["knowledge_sources.id"]),
            sa.PrimaryKeyConstraint("id"),
            sa.UniqueConstraint("document_id", "chunk_index", name="uq_knowledge_chunks_document_index"),
        )
        op.create_index("ix_knowledge_chunks_document_id", "knowledge_chunks", ["document_id"], unique=False)
        op.create_index("ix_knowledge_chunks_source_id", "knowledge_chunks", ["source_id"], unique=False)
        op.create_index("ix_knowledge_chunks_knowledge_type", "knowledge_chunks", ["knowledge_type"], unique=False)
        op.create_index(
            "idx_knowledge_chunks_type_status",
            "knowledge_chunks",
            ["knowledge_type", "status", "review_status"],
            unique=False,
        )
        op.create_index(
            "idx_knowledge_chunks_visibility_status",
            "knowledge_chunks",
            ["visibility", "status"],
            unique=False,
        )


def downgrade() -> None:
    bind = op.get_bind()
    inspector = sa.inspect(bind)
    if inspector.has_table("knowledge_chunks"):
        op.drop_table("knowledge_chunks")
    if inspector.has_table("knowledge_documents"):
        op.drop_table("knowledge_documents")
    if inspector.has_table("knowledge_sources"):
        op.drop_table("knowledge_sources")
