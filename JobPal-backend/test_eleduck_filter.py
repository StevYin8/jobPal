#!/usr/bin/env python3
"""
测试电鸭帖子过滤逻辑
"""

# 模拟 _is_job_post 函数
def _is_job_post(title: str) -> bool:
    """判断是否是招聘帖子"""
    title_lower = title.lower()
    
    # 强排除关键词 - 这些明确不是招聘
    strong_exclude_keywords = [
        "讨论", "吐槽", "分享", "求助", "请问", "咨询", "请教",
        "面经", "离职", "裁员", "跳槽", "迷茫", "何去何从",
        "求教", "虚心", "该怎么", "怎么选", "感到", "决定",
        "新人", "第一次", "建议", "帮忙看看", "合理", "难",
        "失业", "总结", "年终", "创业", "里程", "压力", "困境",
        "验证想法", "先做", "先用",
    ]
    if any(kw in title_lower for kw in strong_exclude_keywords):
        return False
    
    # 强招聘关键词 - 这些明确是招聘
    strong_job_keywords = [
        "招聘", "诚聘", "急招", "内推", "校招", "社招",
        "hiring", "招", "聘",
    ]
    if any(kw in title_lower for kw in strong_job_keywords):
        return True
    
    # 弱招聘关键词 - 需要结合上下文判断
    weak_job_keywords = [
        "岗", "工程师", "设计师", "产品经理",
        "实习", "engineer", "developer", "designer", 
        "前端", "后端", "全栈", "运维", "测试", "架构师",
    ]
    
    # 只有当标题中包含职位相关词汇时才认为是招聘
    return any(kw in title_lower for kw in weak_job_keywords)


# 测试用例 - 从实际输出中提取的标题
test_titles = [
    "[关闭]我想招远程的UI，求大家帮忙看看我这个需求和薪资是否合理",
    "一个iOS创业者的无奈决定",
    "求助，在校学生对未来感到迷茫",
    "想要购买现成的保理业务系统",
    "（新人求教）设计师第一次用电鸭在哪里接单",
    "全栈开发十几年该何去何从",
    "该怎么选职业方向",
    "不想被潜规则36岁的国企女职员",
    "找一个能长期合作的伙伴真难",
    "马上奔三的悲伤",
    "'死了吗' APP 最近在大陆爆火，你怎么看？",
    "也许失业同胞的力量，应该由失业同胞自己凝聚起来",
    "找创业搭子，合作式创业",
    "不再先做产品了，我先用视频验证想法",
    "在一个低信任、高疲劳的城市（BJ），寻找同温层人群，真是太难了",
    "刚开始成为远程工作者，怎么利用起来闲暇时光",
    "作为一名独立开发者的创业里程：在压力与困境中前行",
    "刚入电鸭，有 RuoYi-Vue 开发经验，想尝试远程接单，大家有什么建议？",
    "人到40岁后，失业，会慌吗",
    "人类的未来是什么呢",
    "兄弟们，软著怎么搞呀？",
    "一个失业 8 个月大龄码农的年终总结",
    "当短视频进入「后流量时代」，什么样的内容还值得长期做？",
    "一个双非二本的软件工程应届生该怎么找到一份开发岗实习？",
    "虚心请教remote工作者和国际服游戏搬砖或是一些有外汇收入的老师们",
    # 添加一些真实的招聘标题示例
    "[某公司] 招聘前端工程师",
    "急招 Python 后端开发",
    "诚聘全栈工程师 远程工作",
    "内推：字节跳动招聘 iOS 开发",
    "Hiring: Senior Backend Engineer (Remote)",
]

print("=" * 60)
print("电鸭帖子过滤测试")
print("=" * 60)
print()

job_count = 0
non_job_count = 0

for title in test_titles:
    is_job = _is_job_post(title)
    status = "✓ 招聘" if is_job else "✗ 非招聘"
    
    if is_job:
        job_count += 1
    else:
        non_job_count += 1
    
    print(f"{status:12} | {title}")

print()
print("=" * 60)
print(f"总计: {len(test_titles)} 个帖子")
print(f"识别为招聘: {job_count} 个")
print(f"识别为非招聘: {non_job_count} 个")
print("=" * 60)
