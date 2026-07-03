import os
import sys
import unittest

from sqlalchemy import create_engine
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
    Base.metadata.create_all(engine)
    return sessionmaker(bind=engine)()


def make_empty_db():
    engine = create_engine("sqlite:///:memory:", connect_args={"check_same_thread": False})
    return sessionmaker(bind=engine)()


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
        self.assertGreaterEqual(db.query(KnowledgeSource).count(), 4)
        self.assertGreaterEqual(db.query(KnowledgeDocument).count(), 10)
        self.assertGreaterEqual(db.query(KnowledgeChunk).count(), 18)
        summary = KnowledgeBaseService(db).summary()
        self.assertGreater(summary["by_type"]["career_knowledge"], 0)
        self.assertGreater(summary["by_type"]["resume_template"], 0)
        self.assertGreater(summary["by_type"]["interview_experience"], 0)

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
