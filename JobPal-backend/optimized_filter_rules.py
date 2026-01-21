
def _is_job_post(self, title: str) -> bool:
    """判断是否是招聘帖子（自动优化版本）"""
    title_lower = title.lower()
    
    # 强排除关键词 - 基于数据分析自动生成
    strong_exclude_keywords = [
    ]
    if any(kw in title_lower for kw in strong_exclude_keywords):
        return False
    
    # 强招聘关键词 - 基于数据分析自动生成
    strong_job_keywords = [
        "工程师",
        "招聘",
        "开发工程",
    ]
    if any(kw in title_lower for kw in strong_job_keywords):
        return True
    
    # 弱招聘关键词 - 基于数据分析自动生成
    weak_job_keywords = [
    ]
    
    return any(kw in title_lower for kw in weak_job_keywords)
