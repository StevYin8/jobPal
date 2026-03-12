"""
Active Suggestion Engine for Phase 3.

Generates proactive suggestions based on user stage and context:
- Progress cards (进度卡片)
- Offer comparison (Offer对比)
- Interview preparation (面试准备)
- Stage reminders (阶段提醒)
- Active suggestion cards (主动建议卡)
"""

from datetime import datetime, timedelta
from enum import Enum
from typing import Any, Dict, List, Optional
from pydantic import BaseModel, Field
from dataclasses import dataclass


class UserStage(str, Enum):
    """用户阶段"""
    JUST_STARTED = "刚开始找工作"
    APPLIED = "已投递"
    INTERVIEWING = "面试中"
    GOT_OFFER = "已拿Offer"
    UNKNOWN = "未知"


class SuggestionTrigger(str, Enum):
    """建议触发时机"""
    ENTER_AI_PAGE = "enter_ai_page"
    ASK_FOR_JOBS = "ask_for_jobs"
    STAGE_CHANGE = "stage_change"
    IDLE_TOO_LONG = "idle_too_long"
    NEW_JOBS_AVAILABLE = "new_jobs_available"


class SuggestionPriority(str, Enum):
    """建议优先级"""
    HIGH = "high"
    MEDIUM = "medium"
    LOW = "low"


class ActiveSuggestion(BaseModel):
    """主动建议"""
    suggestion_id: str = Field(default_factory=lambda: str(__import__('uuid').uuid4()))
    title: str
    description: str
    action_text: str
    action_type: str
    priority: SuggestionPriority = SuggestionPriority.MEDIUM
    trigger: SuggestionTrigger
    target_stage: Optional[UserStage] = None
    payload: Optional[Dict[str, Any]] = None
    created_at: str = Field(default_factory=lambda: datetime.now().isoformat())


class StageStrategy(BaseModel):
    """阶段策略"""
    stage: UserStage
    welcome_message: str
    primary_suggestions: List[str]
    action_hints: List[str]
    idle_threshold_days: int = 3


# 阶段策略配置
STAGE_STRATEGIES: Dict[UserStage, StageStrategy] = {
    UserStage.JUST_STARTED: StageStrategy(
        stage=UserStage.JUST_STARTED,
        welcome_message="欢迎使用 JobPal！让我们一起找到适合你的工作。",
        primary_suggestions=[
            "完善求职意向，帮你推荐合适岗位",
            "上传简历，让AI帮你优化",
            "设置职业档案，提升匹配度",
        ],
        action_hints=[
            "建议先明确目标岗位和城市",
            "可以先从热门岗位开始搜索",
            "完善信息后，AI 会给出更精准的建议",
        ],
        idle_threshold_days=3
    ),
    UserStage.APPLIED: StageStrategy(
        stage=UserStage.APPLIED,
        welcome_message="已为你追踪投递进度，继续保持！",
        primary_suggestions=[
            "有 {viewed_count} 个职位HR已读，要跟进吗？",
            "发现 {new_match_count} 个新匹配岗位",
            "优化简历，提升回复率",
        ],
        action_hints=[
            "HR已读的职位可以主动跟进",
            "面试前做好公司调研",
            "保持每天投递，增加机会",
        ],
        idle_threshold_days=2
    ),
    UserStage.INTERVIEWING: StageStrategy(
        stage=UserStage.INTERVIEWING,
        welcome_message="面试中阶段，做好准备拿下Offer！",
        primary_suggestions=[
            "下周有 {interview_count} 场面试，要准备吗？",
            "查看公司背景和常见面试题",
            "模拟面试，提升表现",
        ],
        action_hints=[
            "面试前了解公司背景和业务",
            "准备好自我介绍和项目亮点",
            "准备几个要问面试官的问题",
        ],
        idle_threshold_days=1
    ),
    UserStage.GOT_OFFER: StageStrategy(
        stage=UserStage.GOT_OFFER,
        welcome_message="恭喜拿到Offer！需要帮你分析和决策吗？",
        primary_suggestions=[
            "帮你对比 {offer_count} 个Offer",
            "分析Offer优劣，做出明智决策",
            "准备入职前的事项清单",
        ],
        action_hints=[
            "对比薪资、平台、成长空间",
            "考虑通勤和福利",
            "入职前确认好入职时间",
        ],
        idle_threshold_days=7
    ),
    UserStage.UNKNOWN: StageStrategy(
        stage=UserStage.UNKNOWN,
        welcome_message="你好！我是 JobPal AI 助手，可以帮你找工作、优化简历、准备面试。",
        primary_suggestions=[
            "告诉我你想找什么工作",
            "上传简历，让我帮你优化",
            "搜索你感兴趣的职位",
        ],
        action_hints=[
            "可以先说说你的求职目标",
            "我可以帮你分析职位、优化简历",
        ],
        idle_threshold_days=3
    ),
}


class ActiveSuggestionEngine:
    """主动建议引擎"""
    
    @staticmethod
    def get_stage_strategy(stage: UserStage) -> StageStrategy:
        """获取阶段策略"""
        return STAGE_STRATEGIES.get(stage, STAGE_STRATEGIES[UserStage.UNKNOWN])
    
    @staticmethod
    def generate_welcome_suggestion(
        stage: UserStage,
        context: Optional[Dict[str, Any]] = None
    ) -> ActiveSuggestion:
        """生成进入AI页时的欢迎建议"""
        strategy = ActiveSuggestionEngine.get_stage_strategy(stage)
        context = context or {}
        
        # 替换消息中的变量
        message = strategy.welcome_message
        for key, value in context.items():
            message = message.replace(f"{{{key}}}", str(value))
        
        # 获取第一个主要建议
        primary_suggestion = strategy.primary_suggestions[0] if strategy.primary_suggestions else ""
        for key, value in context.items():
            primary_suggestion = primary_suggestion.replace(f"{{{key}}}", str(value))
        
        return ActiveSuggestion(
            title=message,
            description=primary_suggestion,
            action_text="开始",
            action_type="start_conversation",
            priority=SuggestionPriority.HIGH,
            trigger=SuggestionTrigger.ENTER_AI_PAGE,
            target_stage=stage
        )
    
    @staticmethod
    def generate_progress_suggestion(
        applied_count: int,
        viewed_count: int,
        interview_count: int,
        offer_count: int,
        stage: UserStage
    ) -> ActiveSuggestion:
        """生成进度建议"""
        total_activity = applied_count + viewed_count + interview_count + offer_count
        
        if total_activity == 0:
            return ActiveSuggestion(
                title="开始你的求职之旅",
                description="还没有投递记录，要不要搜索一些合适的岗位？",
                action_text="搜索职位",
                action_type="search_jobs",
                priority=SuggestionPriority.HIGH,
                trigger=SuggestionTrigger.ENTER_AI_PAGE,
                target_stage=UserStage.JUST_STARTED
            )
        
        # 根据阶段给出不同建议
        if stage == UserStage.APPLIED and viewed_count > 0:
            return ActiveSuggestion(
                title=f"有 {viewed_count} 个职位HR已读",
                description="HR已读的职位可以主动跟进，提高回复率",
                action_text="查看已读职位",
                action_type="view_read_jobs",
                priority=SuggestionPriority.MEDIUM,
                trigger=SuggestionTrigger.ENTER_AI_PAGE,
                target_stage=stage,
                payload={"viewed_count": viewed_count}
            )
        
        if stage == UserStage.INTERVIEWING and interview_count > 0:
            return ActiveSuggestion(
                title=f"有 {interview_count} 场面试待准备",
                description="面试前做好充分准备，查看公司背景和常见问题",
                action_text="准备面试",
                action_type="prepare_interview",
                priority=SuggestionPriority.HIGH,
                trigger=SuggestionTrigger.ENTER_AI_PAGE,
                target_stage=stage,
                payload={"interview_count": interview_count}
            )
        
        if stage == UserStage.GOT_OFFER and offer_count > 1:
            return ActiveSuggestion(
                title=f"收到 {offer_count} 个Offer",
                description="多个Offer需要对比分析，帮你做出明智决策",
                action_text="对比Offer",
                action_type="compare_offers",
                priority=SuggestionPriority.HIGH,
                trigger=SuggestionTrigger.ENTER_AI_PAGE,
                target_stage=stage,
                payload={"offer_count": offer_count}
            )
        
        # 默认进度建议
        return ActiveSuggestion(
            title="求职进度",
            description=f"已投递 {applied_count} 份，面试 {interview_count} 场，Offer {offer_count} 个",
            action_text="查看详情",
            action_type="view_progress",
            priority=SuggestionPriority.LOW,
            trigger=SuggestionTrigger.ENTER_AI_PAGE,
            target_stage=stage
        )
    
    @staticmethod
    def generate_idle_reminder(
        stage: UserStage,
        last_active_days: int
    ) -> Optional[ActiveSuggestion]:
        """生成闲置提醒"""
        strategy = ActiveSuggestionEngine.get_stage_strategy(stage)
        
        if last_active_days < strategy.idle_threshold_days:
            return None
        
        idle_messages = {
            UserStage.JUST_STARTED: f"已经 {last_active_days} 天没有看新职位了，要帮你搜一些吗？",
            UserStage.APPLIED: f"已经 {last_active_days} 天没有投递了，继续投递增加机会吧！",
            UserStage.INTERVIEWING: f"面试准备进展如何？需要帮忙准备吗？",
            UserStage.GOT_OFFER: f"Offer决策有疑问吗？可以帮你分析。",
            UserStage.UNKNOWN: f"已经 {last_active_days} 天没来了，需要帮你找工作吗？",
        }
        
        return ActiveSuggestion(
            title="好久不见",
            description=idle_messages.get(stage, "有什么可以帮你的？"),
            action_text="继续",
            action_type="continue_job_hunt",
            priority=SuggestionPriority.MEDIUM,
            trigger=SuggestionTrigger.IDLE_TOO_LONG,
            target_stage=stage
        )
    
    @staticmethod
    def generate_interview_prep_suggestion(
        company_name: str,
        position: str,
        interview_date: Optional[str] = None
    ) -> ActiveSuggestion:
        """生成面试准备建议"""
        return ActiveSuggestion(
            title=f"面试准备：{company_name}",
            description=f"即将面试 {position} 岗位，查看公司背景和常见问题",
            action_text="开始准备",
            action_type="prepare_interview",
            priority=SuggestionPriority.HIGH,
            trigger=SuggestionTrigger.STAGE_CHANGE,
            payload={
                "company_name": company_name,
                "position": position,
                "interview_date": interview_date
            }
        )

    @staticmethod
    def generate_profile_completion_suggestion(
        missing_fields: List[str]
    ) -> Optional[ActiveSuggestion]:
        """生成画像补全建议"""
        missing = [field for field in missing_fields if field]
        if not missing:
            return None

        normalized_titles = {
            "position": "目标岗位",
            "city": "目标城市",
            "salary": "期望薪资",
            "resume": "简历",
            "skills": "核心技能",
        }
        field_titles = [normalized_titles.get(item, item) for item in missing[:3]]

        return ActiveSuggestion(
            title="先补全关键画像",
            description=f"还缺 {', '.join(field_titles)}，补完后推荐会更准",
            action_text="去补充",
            action_type="complete_profile",
            priority=SuggestionPriority.HIGH,
            trigger=SuggestionTrigger.ENTER_AI_PAGE,
            payload={"missing_fields": missing}
        )

    @staticmethod
    def generate_stale_application_suggestion(
        stale_application_count: int
    ) -> Optional[ActiveSuggestion]:
        """生成待跟进投递建议"""
        if stale_application_count <= 0:
            return None

        return ActiveSuggestion(
            title=f"有 {stale_application_count} 个投递待跟进",
            description="这些岗位已经等待一段时间了，适合今天优先处理",
            action_text="查看跟进",
            action_type="follow_up_applications",
            priority=SuggestionPriority.HIGH,
            trigger=SuggestionTrigger.ENTER_AI_PAGE,
            target_stage=UserStage.APPLIED,
            payload={"stale_application_count": stale_application_count}
        )

    @staticmethod
    def generate_resume_refresh_suggestion(
        has_resume: bool,
        response_rate: Optional[float] = None
    ) -> Optional[ActiveSuggestion]:
        """生成简历刷新建议"""
        if not has_resume:
            return ActiveSuggestion(
                title="先准备一份可投递简历",
                description="你还没有可用简历，先生成或上传一份会更快进入闭环",
                action_text="生成简历",
                action_type="optimize_resume",
                priority=SuggestionPriority.HIGH,
                trigger=SuggestionTrigger.ENTER_AI_PAGE,
            )

        if response_rate is not None and response_rate < 0.15:
            return ActiveSuggestion(
                title="建议刷新简历表达",
                description=f"当前响应率约 {response_rate:.0%}，可以先优化摘要和项目成果",
                action_text="优化简历",
                action_type="optimize_resume",
                priority=SuggestionPriority.MEDIUM,
                trigger=SuggestionTrigger.ENTER_AI_PAGE,
                payload={"response_rate": response_rate}
            )

        return None
    
    @staticmethod
    def generate_offer_comparison_suggestion(
        offers: List[Dict[str, Any]]
    ) -> ActiveSuggestion:
        """生成Offer对比建议"""
        offer_count = len(offers)
        company_names = [o.get("company_name", "") for o in offers[:3]]
        
        return ActiveSuggestion(
            title=f"收到 {offer_count} 个Offer",
            description=f"对比 {', '.join(company_names)} 等 {offer_count} 个Offer，帮你分析优劣",
            action_text="开始对比",
            action_type="compare_offers",
            priority=SuggestionPriority.HIGH,
            trigger=SuggestionTrigger.STAGE_CHANGE,
            payload={"offers": offers}
        )
    
    @staticmethod
    def generate_new_jobs_suggestion(
        new_count: int,
        match_score_avg: float = 0
    ) -> ActiveSuggestion:
        """生成新职位提醒"""
        return ActiveSuggestion(
            title=f"发现 {new_count} 个新匹配岗位",
            description=f"根据你的求职意向，找到了 {new_count} 个新职位，平均匹配度 {match_score_avg:.0f}%",
            action_text="查看推荐",
            action_type="view_recommendations",
            priority=SuggestionPriority.MEDIUM,
            trigger=SuggestionTrigger.NEW_JOBS_AVAILABLE
        )
    
    @staticmethod
    def generate_batch_suggestions(
        stage: UserStage,
        context: Dict[str, Any]
    ) -> List[ActiveSuggestion]:
        """批量生成建议（用于进入AI页时）"""
        suggestions = []
        
        # 1. 欢迎建议
        suggestions.append(ActiveSuggestionEngine.generate_welcome_suggestion(stage, context))

        # 2. 画像补全建议
        profile_completion = ActiveSuggestionEngine.generate_profile_completion_suggestion(
            context.get("profile_missing_fields", [])
        )
        if profile_completion:
            suggestions.append(profile_completion)
        
        # 3. 进度建议
        progress_suggestion = ActiveSuggestionEngine.generate_progress_suggestion(
            applied_count=context.get("applied_count", 0),
            viewed_count=context.get("viewed_count", 0),
            interview_count=context.get("interview_count", 0),
            offer_count=context.get("offer_count", 0),
            stage=stage
        )
        if progress_suggestion.priority == SuggestionPriority.HIGH:
            suggestions.append(progress_suggestion)

        # 4. 投递跟进建议
        stale_application = ActiveSuggestionEngine.generate_stale_application_suggestion(
            context.get("stale_application_count", 0)
        )
        if stale_application and stage == UserStage.APPLIED:
            suggestions.append(stale_application)

        # 5. 简历刷新建议
        resume_refresh = ActiveSuggestionEngine.generate_resume_refresh_suggestion(
            has_resume=context.get("has_resume", True),
            response_rate=context.get("response_rate")
        )
        if resume_refresh:
            suggestions.append(resume_refresh)

        # 6. 面试准备建议
        upcoming_interviews = context.get("upcoming_interviews") or []
        if stage == UserStage.INTERVIEWING and upcoming_interviews:
            interview = upcoming_interviews[0]
            suggestions.append(
                ActiveSuggestionEngine.generate_interview_prep_suggestion(
                    company_name=interview.get("company_name", "目标公司"),
                    position=interview.get("position", "目标岗位"),
                    interview_date=interview.get("interview_date")
                )
            )

        # 7. Offer 对比建议
        offers = context.get("offers") or []
        if stage == UserStage.GOT_OFFER and len(offers) >= 2:
            suggestions.append(
                ActiveSuggestionEngine.generate_offer_comparison_suggestion(offers)
            )
        
        # 8. 闲置提醒
        last_active_days = context.get("last_active_days", 0)
        idle_reminder = ActiveSuggestionEngine.generate_idle_reminder(stage, last_active_days)
        if idle_reminder:
            suggestions.append(idle_reminder)
        
        # 9. 新职位提醒
        new_jobs_count = context.get("new_jobs_count", 0)
        if new_jobs_count > 0:
            suggestions.append(ActiveSuggestionEngine.generate_new_jobs_suggestion(
                new_count=new_jobs_count,
                match_score_avg=context.get("match_score_avg", 0)
            ))
        
        return suggestions
