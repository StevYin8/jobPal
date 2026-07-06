import os
import sys
import unittest

from sqlalchemy import create_engine, event
from sqlalchemy.orm import sessionmaker

PROJECT_ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
if PROJECT_ROOT not in sys.path:
    sys.path.insert(0, PROJECT_ROOT)

from app.database import Base  # noqa: E402
from app.models import KnowledgeChunk, KnowledgeDocument, KnowledgeSource  # noqa: E402
from app.services.agent.knowledge_base_service import KnowledgeBaseService  # noqa: E402
from app.services.agent.rag_service import RAGService  # noqa: E402


def make_db():
    engine = create_engine("sqlite:///:memory:", connect_args={"check_same_thread": False})
    _enable_sqlite_foreign_keys(engine)
    Base.metadata.create_all(engine)
    return sessionmaker(bind=engine, autoflush=False)()


def make_empty_db():
    engine = create_engine("sqlite:///:memory:", connect_args={"check_same_thread": False})
    _enable_sqlite_foreign_keys(engine)
    return sessionmaker(bind=engine, autoflush=False)()


def _enable_sqlite_foreign_keys(engine):
    @event.listens_for(engine, "connect")
    def _set_sqlite_pragma(dbapi_connection, _connection_record):
        cursor = dbapi_connection.cursor()
        cursor.execute("PRAGMA foreign_keys=ON")
        cursor.close()


class TestRAGKnowledgeBase(unittest.TestCase):
    def test_seed_default_knowledge_creates_missing_tables_for_local_dashboard(self):
        db = make_empty_db()

        result = KnowledgeBaseService(db).seed_default_knowledge()

        self.assertTrue(result["ok"])
        self.assertTrue(KnowledgeBaseService(db).tables_ready())
        self.assertGreater(db.query(KnowledgeChunk).count(), 0)

    def test_seed_default_knowledge_creates_sources_documents_and_chunks(self):
        db = make_db()

        result = KnowledgeBaseService(db).seed_default_knowledge()

        self.assertTrue(result["ok"])
        self.assertGreaterEqual(db.query(KnowledgeSource).count(), 6)
        self.assertGreaterEqual(db.query(KnowledgeDocument).count(), 28)
        self.assertGreaterEqual(db.query(KnowledgeChunk).count(), 42)
        summary = KnowledgeBaseService(db).summary()
        self.assertGreater(summary["by_type"]["career_knowledge"], 0)
        self.assertGreater(summary["by_type"]["resume_template"], 0)
        self.assertGreater(summary["by_type"]["interview_experience"], 0)
        self.assertIn("0.90", summary["quality_score_rubric"])

    def test_quality_scores_are_explainable_for_internal_and_public_sources(self):
        db = make_db()
        KnowledgeBaseService(db).seed_default_knowledge()

        internal_doc = db.query(KnowledgeDocument).filter(KnowledgeDocument.id == "kb_doc_job_search_os").one()
        public_doc = db.query(KnowledgeDocument).filter(KnowledgeDocument.id == "kb_doc_mit_targeted_resume").one()
        public_chunk = (
            db.query(KnowledgeChunk)
            .filter(KnowledgeChunk.document_id == "kb_doc_mit_targeted_resume")
            .order_by(KnowledgeChunk.chunk_index)
            .first()
        )

        self.assertAlmostEqual(internal_doc.quality_score, 0.82)
        self.assertAlmostEqual(public_doc.quality_score, 0.9)
        self.assertIn("source_url", public_doc.metadata_json)
        self.assertEqual(public_chunk.metadata_json["source_label"], "MIT CAPD Resumes")

    def test_document_crud_regenerates_chunks_and_deletes_document(self):
        db = make_db()
        service = KnowledgeBaseService(db)

        created = service.upsert_document(
            {
                "title": "测试上传面试题库",
                "knowledge_type": "interview_experience",
                "document_type": "uploaded",
                "summary": "用于验证 RAG 文档管理。",
                "content": "第一段：行为面试要准备 STAR。\n\n第二段：项目深挖要讲清背景、动作、结果。",
            }
        )

        self.assertTrue(created["ok"])
        document_id = created["document"]["id"]
        self.assertGreater(created["chunks_rebuilt"], 0)
        self.assertAlmostEqual(created["document"]["quality_score"], 0.72)
        self.assertIn("STAR", service.get_document(document_id)["document"]["content"])

        updated = service.upsert_document(
            {
                "title": "测试上传面试题库",
                "knowledge_type": "interview_experience",
                "document_type": "uploaded",
                "summary": "编辑后用于验证 RAG 文档管理。",
                "content": "第一段：行为面试要准备 STAR。\n\n第二段：项目深挖要补充失败复盘和反问。",
            },
            document_id=document_id,
        )

        self.assertTrue(updated["ok"])
        self.assertGreater(updated["chunks_rebuilt"], 0)
        self.assertAlmostEqual(updated["document"]["quality_score"], 0.76)
        self.assertIn("失败复盘", service.get_document(document_id)["document"]["content"])

        deleted = service.delete_document(document_id)

        self.assertTrue(deleted["ok"])
        self.assertGreater(deleted["chunks_deleted"], 0)
        self.assertIsNone(db.query(KnowledgeDocument).filter(KnowledgeDocument.id == document_id).first())
        self.assertEqual(db.query(KnowledgeChunk).filter(KnowledgeChunk.document_id == document_id).count(), 0)

    def test_rag_reads_persistent_resume_and_interview_knowledge(self):
        db = make_db()
        KnowledgeBaseService(db).seed_default_knowledge()

        resume_payload = RAGService(db).retrieve(
            query_text="AI Agent RAG 简历怎么写",
            intent="resume_diagnosis",
            knowledge_types=["resume_template"],
            limit=4,
        )
        interview_payload = RAGService(db).retrieve(
            query_text="RAG 工具调用面试会问什么",
            intent="interview_prep",
            knowledge_types=["interview_experience"],
            limit=4,
        )

        self.assertTrue(resume_payload["items"])
        self.assertTrue(interview_payload["items"])
        self.assertEqual(resume_payload["items"][0]["metadata"]["source"], "knowledge_base")
        self.assertEqual(interview_payload["items"][0]["metadata"]["source"], "knowledge_base")
        self.assertIn("resume_template", {item["source_type"] for item in resume_payload["items"]})
        self.assertIn("interview_experience", {item["source_type"] for item in interview_payload["items"]})


if __name__ == "__main__":
    unittest.main()
