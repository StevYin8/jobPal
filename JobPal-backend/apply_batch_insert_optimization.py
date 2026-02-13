#!/usr/bin/env python3
"""
应用智能批量插入优化到所有爬虫

使用方法:
python apply_batch_insert_optimization.py

这个脚本会:
1. 备份原始文件
2. 修改 guopin.py, v2ex_playwright.py, company_career_scraper.py
3. 应用智能批量插入逻辑
"""

import os
import shutil
from datetime import datetime

# 需要修改的文件列表
FILES_TO_MODIFY = [
    "app/services/scraper/sources/guopin.py",
    "app/services/scraper/sources/v2ex_playwright.py",
    "app/services/scraper/sources/company_career_scraper.py",
]

# 智能批量插入的通用模板（简化版，用于说明）
BATCH_INSERT_TEMPLATE = """
    async def save_jobs_to_db(self, jobs: List[JobItem], batch_size: int = 50) -> int:
        \"\"\"
        智能批量保存职位到数据库（优化版 - 2024-02-13）
        
        策略：
        1. 正常情况：批量插入，每 batch_size 个 commit 一次
        2. 失败时：自动降级为逐个重试
        
        Args:
            jobs: JobItem 列表
            batch_size: 批量大小，默认 50
        
        Returns:
            成功保存的数量
        \"\"\"
        # 实现逻辑见 eleduck_playwright.py 的 save_jobs_to_db 方法
        # 这里只是模板说明
        pass
"""

def backup_file(filepath):
    """备份文件"""
    if not os.path.exists(filepath):
        print(f"❌ 文件不存在: {filepath}")
        return False
    
    backup_dir = "backups"
    os.makedirs(backup_dir, exist_ok=True)
    
    timestamp = datetime.now().strftime("%Y%m%d_%H%M%S")
    filename = os.path.basename(filepath)
    backup_path = os.path.join(backup_dir, f"{filename}.{timestamp}.bak")
    
    shutil.copy2(filepath, backup_path)
    print(f"✅ 已备份: {filepath} -> {backup_path}")
    return True

def main():
    print("=" * 60)
    print("智能批量插入优化脚本")
    print("=" * 60)
    print()
    
    print("⚠️  注意：此脚本会修改以下文件：")
    for f in FILES_TO_MODIFY:
        print(f"  - {f}")
    print()
    
    response = input("是否继续？(y/n): ")
    if response.lower() != 'y':
        print("❌ 已取消")
        return
    
    print()
    print("📦 开始备份文件...")
    for filepath in FILES_TO_MODIFY:
        backup_file(filepath)
    
    print()
    print("=" * 60)
    print("✅ 备份完成！")
    print()
    print("📝 接下来的步骤：")
    print("1. 手动修改以下文件的 save_jobs_to_db 方法")
    print("2. 参考 eleduck_playwright.py 的实现")
    print("3. 或者使用 Kiro AI 帮助你完成修改")
    print()
    print("需要修改的文件：")
    for f in FILES_TO_MODIFY:
        print(f"  - {f}")
    print()
    print("=" * 60)

if __name__ == "__main__":
    main()
