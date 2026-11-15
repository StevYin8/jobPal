"""Conservative evidence checks. Model-proposed citations are not proof."""
import difflib
import re

from app.services.agent.runtime.state import digest


def normalize(text):
    return re.sub(r"[\s#*`>]+", "", text or "")


def verify_candidate(source, payload, confirmed=()):
    original = normalize(source["resume_text"])
    content = payload["content"]
    checks, gaps = [], []
    claims = payload["claims"]
    # Cover every non-heading content line; an omitted claim must never hide
    # an unsupported assertion in the body.
    lines = [line.strip() for line in content.splitlines() if normalize(line)]
    items = {normalize(claim["text"]): claim for claim in claims}
    for line in lines:
        key = normalize(line)
        item = items.get(key)
        claim_id = digest({"content_hash": digest(content), "text": key})
        supported = key in original or claim_id in confirmed
        # A quote is shown to the reviewer, not used to bless a paraphrase
        # whose entailment cannot be mechanically established.
        checks.append({"id": claim_id, "text": line, "supported": supported,
                       "source_quote": (item or {}).get("source_quote", "")})
        if not supported:
            gaps.append({"id": claim_id, "text": line, "reason": "需要核对改写表述与原始经历是否一致"})
    if not lines:
        return {"verdict": "FAIL", "checks": [], "gaps": [{"reason": "候选内容为空"}], "repairable": True}
    return {"verdict": "PASS" if not gaps else "INCONCLUSIVE", "checks": checks, "gaps": gaps, "repairable": True}


def preview(source, artifact, plan_version):
    payload = artifact.payload
    diff = "\n".join(difflib.unified_diff(source["resume_text"].splitlines(), payload["content"].splitlines(),
                                        fromfile="原简历", tofile="候选版本", lineterm=""))
    snapshot = {"candidate_id": artifact.id, "content_hash": digest(payload["content"]),
                "source_hash": digest(source), "plan_version": plan_version, "diff": diff}
    return {**snapshot, "preview_hash": digest(snapshot)}


def verify_saved(run, artifact, approved):
    checks = {
        "owner": artifact is not None and artifact.user_id == run.user_id,
        "saved": artifact is not None and artifact.status == "saved",
        "content": artifact is not None and digest(artifact.payload["content"]) == approved.get("content_hash"),
        "operation": artifact is not None and artifact.operation_id == approved.get("operation_id"),
    }
    return {"verdict": "PASS" if all(checks.values()) else "FAIL", "checks": checks,
            "evidence_refs": [artifact.id] if artifact else [], "repairable": False}
