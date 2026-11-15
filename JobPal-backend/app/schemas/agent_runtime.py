"""Strict public input and model-decision contracts for Jojo runs."""
from typing import Any, Dict, List, Literal, Optional

from pydantic import BaseModel, ConfigDict, Field, model_validator


class StrictModel(BaseModel):
    model_config = ConfigDict(extra="forbid")


class InputRefs(StrictModel):
    resume_id: Optional[str] = Field(None, max_length=64)
    job_id: Optional[int] = Field(None, gt=0)
    jd_text: Optional[str] = Field(None, min_length=20, max_length=12000)

    @model_validator(mode="after")
    def one_jd_source(self):
        if self.job_id is not None and self.jd_text is not None:
            raise ValueError("Choose a job or provide JD text, not both")
        return self


class RunGoal(StrictModel):
    instruction: str = Field(min_length=1, max_length=2000)


class CreateRun(StrictModel):
    client_request_id: str = Field(min_length=1, max_length=120)
    conversation_id: str = Field(min_length=1, max_length=120)
    task_type: Literal["resume_targeted_revision"] = "resume_targeted_revision"
    goal: RunGoal
    input_refs: InputRefs = Field(default_factory=InputRefs)


class RunMutation(StrictModel):
    request_id: str = Field(min_length=1, max_length=120)
    expected_version: int = Field(ge=0)


class SupplyInput(RunMutation):
    waiting_id: str = Field(min_length=1, max_length=80)
    input_refs: InputRefs = Field(default_factory=InputRefs)
    confirmed_claim_ids: List[str] = Field(default_factory=list, max_length=100)
    candidate_id: Optional[str] = Field(None, max_length=80)
    answer: Optional[str] = Field(None, min_length=1, max_length=2000)


class Steering(RunMutation):
    instruction: str = Field(min_length=1, max_length=2000)


class ResolveApproval(RunMutation):
    decision: Literal["approve", "reject"]
    preview_hash: str = Field(min_length=64, max_length=64)


class ToolIntent(StrictModel):
    name: Literal["resume.parse", "resume.draft", "resume.version_create"]
    version: str
    arguments: Dict[str, Any] = Field(default_factory=dict)


class RunDecision(StrictModel):
    decision_type: Literal["call_tool", "request_input", "revise_plan", "request_verification", "report_blocked"]
    tool: Optional[ToolIntent] = None
    reason_summary: str = Field(default="", max_length=300)
    question: Optional[str] = Field(None, max_length=300)
    plan: Optional[List[str]] = Field(None, max_length=10)

    @model_validator(mode="after")
    def validate_decision(self):
        if (self.decision_type == "call_tool") != (self.tool is not None):
            raise ValueError("Only call_tool must have a tool")
        if self.decision_type == "request_input" and not self.question:
            raise ValueError("request_input requires a question")
        if self.decision_type == "revise_plan" and not self.plan:
            raise ValueError("revise_plan requires a plan")
        return self


class DraftClaim(StrictModel):
    text: str = Field(min_length=1, max_length=1000)
    source_quote: str = Field(default="", max_length=2000)


class ResumeDraft(StrictModel):
    title: str = Field(min_length=1, max_length=255)
    content: str = Field(min_length=80, max_length=20000)
    claims: List[DraftClaim] = Field(min_length=1, max_length=100)
    changes: List[str] = Field(min_length=1, max_length=30)
