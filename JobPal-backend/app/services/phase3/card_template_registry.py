"""
Card Template Registry for Phase 3.

Provides standardized card templates for AI responses:
- Job cards (职位卡片)
- Resume cards (简历卡片)
- Form cards (表单卡片)
- Confirmation cards (确认卡片)
- Progress cards (进度卡片)
- Offer comparison cards (Offer对比卡片)
"""

from enum import Enum
from typing import Any, Dict, List, Optional
from pydantic import BaseModel, Field
from dataclasses import dataclass


class CardType(str, Enum):
    """卡片类型枚举"""
    JOB = "job_card"
    RESUME = "resume_card"
    FORM = "form_card"
    CONFIRMATION = "confirmation_card"
    PROGRESS = "progress_card"
    OFFER_COMPARISON = "offer_comparison_card"
    INTERVIEW_PREP = "interview_prep_card"
    SUGGESTION = "suggestion_card"
    RESULT = "result_card"


class CardAction(BaseModel):
    """卡片动作"""
    action_type: str = Field(..., description="动作类型: favorite, apply, add_home, view, edit, delete, export, confirm, cancel")
    label: str = Field(..., description="按钮文案")
    style: str = Field(default="primary", description="按钮样式: primary, secondary, danger, link")
    enabled: bool = Field(default=True)
    requires_confirmation: bool = Field(default=False)
    payload: Optional[Dict[str, Any]] = None


class JobCardData(BaseModel):
    """职位卡片数据"""
    job_id: str
    job_title: str
    company_name: str
    location: str
    salary_range: Optional[str] = None
    jd_summary: Optional[str] = None
    publish_time: Optional[str] = None
    match_score: Optional[int] = None
    is_favorited: bool = False
    is_on_homepage: bool = False
    source_url: Optional[str] = None


class ResumeCardData(BaseModel):
    """简历卡片数据"""
    resume_id: str
    title: str
    match_score: Optional[int] = None
    updated_at: str
    source: str = "ai_generated"
    is_default: bool = False
    file_type: str = "txt"


class FormFieldOption(BaseModel):
    """表单字段选项"""
    label: str
    value: str


class FormField(BaseModel):
    """表单字段"""
    field_id: str
    field_type: str = Field(..., description="类型: text, select, multi_select, slider, radio")
    label: str
    placeholder: Optional[str] = None
    required: bool = False
    options: Optional[List[FormFieldOption]] = None
    default_value: Optional[str] = None
    min_value: Optional[float] = None
    max_value: Optional[float] = None


class FormCardData(BaseModel):
    """表单卡片数据"""
    form_id: str
    title: str
    description: Optional[str] = None
    fields: List[FormField]
    submit_action: str = "submit"


class ConfirmationCardData(BaseModel):
    """确认卡片数据"""
    confirmation_id: str
    action_type: str
    title: str
    description: str
    details: Optional[Dict[str, Any]] = None
    confirm_label: str = "确认"
    cancel_label: str = "取消"
    risk_warning: Optional[str] = None


class ProgressCardData(BaseModel):
    """进度卡片数据"""
    applied_count: int = 0
    viewed_count: int = 0
    interview_count: int = 0
    offer_count: int = 0
    last_updated: str


class OfferComparisonItem(BaseModel):
    """Offer 对比项"""
    company_name: str
    position: str
    salary: str
    location: str
    pros: List[str] = []
    cons: List[str] = []


class OfferComparisonCardData(BaseModel):
    """Offer 对比卡片数据"""
    comparison_id: str
    offers: List[OfferComparisonItem]
    ai_suggestion: Optional[str] = None
    comparison_dimensions: List[str] = ["薪资", "平台", "地点", "成长性", "稳定性"]


class InterviewPrepCardData(BaseModel):
    """面试准备卡片数据"""
    company_name: str
    position: str
    interview_date: Optional[str] = None
    company_background: Optional[str] = None
    common_questions: List[str] = []
    interview_tips: List[str] = []
    historical_experience: Optional[str] = None


class Card(BaseModel):
    """通用卡片模型"""
    card_id: str = Field(default_factory=lambda: str(__import__('uuid').uuid4()))
    card_type: CardType
    data: Dict[str, Any]
    actions: List[CardAction] = []
    compact_mode: bool = True
    created_at: str = Field(default_factory=lambda: __import__('datetime').datetime.now().isoformat())


class CardTemplateRegistry:
    """卡片模板注册中心"""
    
    _templates: Dict[CardType, Dict] = {}
    
    @classmethod
    def register_template(cls, card_type: CardType, template: Dict) -> None:
        """注册卡片模板"""
        cls._templates[card_type] = template
    
    @classmethod
    def get_template(cls, card_type: CardType) -> Optional[Dict]:
        """获取卡片模板"""
        return cls._templates.get(card_type)
    
    @classmethod
    def create_job_card(
        cls,
        data: JobCardData,
        actions: Optional[List[CardAction]] = None
    ) -> Card:
        """创建职位卡片"""
        default_actions = [
            CardAction(action_type="view", label="查看详情", style="secondary"),
            CardAction(
                action_type="favorite",
                label="已收藏" if data.is_favorited else "收藏",
                style="primary" if not data.is_favorited else "secondary",
                requires_confirmation=False
            ),
            CardAction(
                action_type="add_home",
                label="已加首页" if data.is_on_homepage else "加首页",
                style="link"
            ),
        ]
        
        return Card(
            card_type=CardType.JOB,
            data=data.model_dump(),
            actions=actions or default_actions
        )
    
    @classmethod
    def create_resume_card(
        cls,
        data: ResumeCardData,
        actions: Optional[List[CardAction]] = None
    ) -> Card:
        """创建简历卡片"""
        default_actions = [
            CardAction(action_type="view", label="查看", style="primary"),
            CardAction(action_type="edit", label="编辑", style="secondary"),
            CardAction(action_type="export", label="导出PDF", style="link"),
            CardAction(action_type="delete", label="删除", style="danger", requires_confirmation=True),
        ]
        
        return Card(
            card_type=CardType.RESUME,
            data=data.model_dump(),
            actions=actions or default_actions
        )
    
    @classmethod
    def create_form_card(
        cls,
        data: FormCardData,
        actions: Optional[List[CardAction]] = None
    ) -> Card:
        """创建表单卡片"""
        default_actions = [
            CardAction(action_type="submit", label="提交", style="primary"),
        ]
        
        return Card(
            card_type=CardType.FORM,
            data=data.model_dump(),
            actions=actions or default_actions,
            compact_mode=False
        )
    
    @classmethod
    def create_confirmation_card(
        cls,
        data: ConfirmationCardData,
        actions: Optional[List[CardAction]] = None
    ) -> Card:
        """创建确认卡片"""
        default_actions = [
            CardAction(action_type="cancel", label=data.cancel_label, style="secondary"),
            CardAction(
                action_type="confirm",
                label=data.confirm_label,
                style="primary" if not data.risk_warning else "danger",
                requires_confirmation=True
            ),
        ]
        
        return Card(
            card_type=CardType.CONFIRMATION,
            data=data.model_dump(),
            actions=actions or default_actions
        )
    
    @classmethod
    def create_progress_card(
        cls,
        data: ProgressCardData,
        actions: Optional[List[CardAction]] = None
    ) -> Card:
        """创建进度卡片"""
        default_actions = [
            CardAction(action_type="view_details", label="查看详情", style="secondary"),
            CardAction(action_type="continue_apply", label="继续投递", style="primary"),
        ]
        
        return Card(
            card_type=CardType.PROGRESS,
            data=data.model_dump(),
            actions=actions or default_actions
        )
    
    @classmethod
    def create_offer_comparison_card(
        cls,
        data: OfferComparisonCardData,
        actions: Optional[List[CardAction]] = None
    ) -> Card:
        """创建 Offer 对比卡片"""
        default_actions = [
            CardAction(action_type="view_details", label="详细对比", style="secondary"),
        ]
        
        return Card(
            card_type=CardType.OFFER_COMPARISON,
            data=data.model_dump(),
            actions=actions or default_actions,
            compact_mode=False
        )
    
    @classmethod
    def create_interview_prep_card(
        cls,
        data: InterviewPrepCardData,
        actions: Optional[List[CardAction]] = None
    ) -> Card:
        """创建面试准备卡片"""
        default_actions = [
            CardAction(action_type="start_prep", label="开始准备", style="primary"),
            CardAction(action_type="view_tips", label="面试技巧", style="secondary"),
        ]
        
        return Card(
            card_type=CardType.INTERVIEW_PREP,
            data=data.model_dump(),
            actions=actions or default_actions
        )
    
    @classmethod
    def create_result_card(
        cls,
        title: str,
        message: str,
        success: bool = True,
        actions: Optional[List[CardAction]] = None
    ) -> Card:
        """创建结果卡片"""
        default_actions = [
            CardAction(action_type="dismiss", label="好的", style="primary"),
        ]
        
        return Card(
            card_type=CardType.RESULT,
            data={
                "title": title,
                "message": message,
                "success": success,
                "icon": "checkmark.circle.fill" if success else "xmark.circle.fill"
            },
            actions=actions or default_actions
        )


# 初始化默认模板
def initialize_default_templates():
    """初始化默认卡片模板"""
    CardTemplateRegistry.register_template(CardType.JOB, {
        "display_fields": ["job_title", "company_name", "location", "salary_range"],
        "compact_display": "{job_title} · {company_name} · {location} · {salary_range}",
        "actions": ["view", "favorite", "add_home"]
    })
    
    CardTemplateRegistry.register_template(CardType.RESUME, {
        "display_fields": ["title", "match_score", "updated_at"],
        "compact_display": "{title} · 匹配度 {match_score}% · {updated_at}",
        "actions": ["view", "edit", "export", "delete"]
    })
    
    CardTemplateRegistry.register_template(CardType.CONFIRMATION, {
        "display_fields": ["title", "description"],
        "actions": ["confirm", "cancel"]
    })


# 模块加载时初始化
initialize_default_templates()