#!/usr/bin/env python3
"""
抓取电鸭500个帖子，分析特征，自动优化过滤规则
"""
import asyncio
import json
import re
from collections import Counter
from datetime import datetime
from typing import List, Dict, Any
from playwright.async_api import async_playwright
from urllib.parse import urljoin

class EleduckAnalyzer:
    """电鸭帖子分析器"""
    
    def __init__(self):
        self.posts = []
        self.job_posts = []
        self.non_job_posts = []
        
    async def scrape_posts(self, target_count: int = 500):
        """抓取指定数量的帖子"""
        print("=" * 80)
        print(f"开始抓取电鸭帖子（目标: {target_count} 个）")
        print("=" * 80)
        
        async with async_playwright() as p:
            browser = await p.chromium.launch(
                headless=True,
                executable_path="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
                args=["--disable-blink-features=AutomationControlled"]
            )
            
            context = await browser.new_context(
                user_agent="Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36",
                viewport={"width": 1920, "height": 1080},
                locale='zh-CN',
            )
            
            page = await context.new_page()
            
            # 先访问首页建立session
            await page.goto("https://eleduck.com", wait_until='domcontentloaded', timeout=30000)
            await asyncio.sleep(1)
            
            try:
                # 使用分页方式抓取 - 使用正确的招聘频道URL
                page_num = 1
                max_pages = 20  # 最多抓取20页
                no_new_posts_count = 0
                
                while len(self.posts) < target_count and page_num <= max_pages:
                    url = f"https://eleduck.com/jobs-channel?page={page_num}"
                    print(f"\n访问第 {page_num} 页: {url}")
                    
                    try:
                        await page.goto(url, wait_until='domcontentloaded', timeout=30000)
                        await asyncio.sleep(2)
                        
                        # 提取当前页面的帖子
                        old_count = len(self.posts)
                        new_posts = await self._extract_posts_from_page(page)
                        
                        # 去重添加
                        for post in new_posts:
                            if post['id'] not in [p['id'] for p in self.posts]:
                                self.posts.append(post)
                        
                        new_count = len(self.posts) - old_count
                        print(f"  本页新增: {new_count} 个 | 总计: {len(self.posts)} 个帖子")
                        
                        # 如果连续3页没有新帖子，说明已经到底了
                        if new_count == 0:
                            no_new_posts_count += 1
                            if no_new_posts_count >= 3:
                                print(f"\n连续 {no_new_posts_count} 页没有新帖子，停止抓取")
                                break
                        else:
                            no_new_posts_count = 0
                        
                        page_num += 1
                        
                    except Exception as e:
                        print(f"  抓取第 {page_num} 页失败: {e}")
                        break
                
                print(f"\n✓ 抓取完成！共获取 {len(self.posts)} 个帖子")
                
            finally:
                await browser.close()
    
    async def _extract_posts_from_page(self, page) -> List[Dict[str, Any]]:
        """从页面提取帖子"""
        posts = []
        
        try:
            post_elements = await page.query_selector_all('.post-item')
            
            for element in post_elements:
                try:
                    link_elem = await element.query_selector('a[href*="/posts/"], a[href*="/tposts/"]')
                    if not link_elem:
                        continue
                    
                    title = await link_elem.inner_text()
                    href = await link_elem.get_attribute('href')
                    
                    if not title or not href:
                        continue
                    
                    # 提取内容预览
                    content = ""
                    content_elem = await element.query_selector('.body, .content, [class*="content"]')
                    if content_elem:
                        content = await content_elem.inner_text()
                    
                    post_id = href.split('/')[-1]
                    
                    posts.append({
                        'id': post_id,
                        'title': title.strip(),
                        'url': urljoin("https://eleduck.com", href),
                        'content': content.strip()[:200] if content else "",
                    })
                    
                except Exception as e:
                    continue
        
        except Exception as e:
            pass
        
        return posts
    
    def manual_classify(self):
        """手动分类帖子（用于训练）"""
        print("\n" + "=" * 80)
        print("手动分类帖子（用于分析特征）")
        print("=" * 80)
        print("\n说明：")
        print("  - 输入 'y' 表示这是招聘帖")
        print("  - 输入 'n' 表示这不是招聘帖")
        print("  - 输入 'q' 退出分类")
        print("  - 输入 's' 跳过当前帖子")
        print()
        
        # 只分类前100个帖子作为样本
        sample_size = min(100, len(self.posts))
        
        for i, post in enumerate(self.posts[:sample_size], 1):
            print(f"\n[{i}/{sample_size}] {post['title']}")
            print(f"URL: {post['url']}")
            if post['content']:
                print(f"预览: {post['content'][:100]}...")
            
            while True:
                choice = input("\n是否为招聘帖? [y/n/s/q]: ").lower().strip()
                
                if choice == 'q':
                    print("\n退出分类")
                    return
                elif choice == 's':
                    break
                elif choice == 'y':
                    post['is_job'] = True
                    self.job_posts.append(post)
                    break
                elif choice == 'n':
                    post['is_job'] = False
                    self.non_job_posts.append(post)
                    break
                else:
                    print("无效输入，请输入 y/n/s/q")
        
        print(f"\n分类完成！")
        print(f"  招聘帖: {len(self.job_posts)} 个")
        print(f"  非招聘帖: {len(self.non_job_posts)} 个")
    
    def auto_classify(self):
        """使用规则自动分类所有帖子"""
        print("\n" + "=" * 80)
        print("使用当前规则自动分类所有帖子")
        print("=" * 80)
        
        for post in self.posts:
            if 'is_job' not in post:  # 跳过已手动分类的
                post['is_job'] = self._is_job_post_current(post['title'])
                
                if post['is_job']:
                    self.job_posts.append(post)
                else:
                    self.non_job_posts.append(post)
        
        print(f"\n分类结果:")
        print(f"  招聘帖: {len(self.job_posts)} 个 ({len(self.job_posts)/len(self.posts)*100:.1f}%)")
        print(f"  非招聘帖: {len(self.non_job_posts)} 个 ({len(self.non_job_posts)/len(self.posts)*100:.1f}%)")
    
    def _is_job_post_current(self, title: str) -> bool:
        """当前的过滤规则"""
        title_lower = title.lower()
        
        # 强排除关键词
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
        
        # 强招聘关键词
        strong_job_keywords = [
            "招聘", "诚聘", "急招", "内推", "校招", "社招",
            "hiring", "招", "聘",
        ]
        if any(kw in title_lower for kw in strong_job_keywords):
            return True
        
        # 弱招聘关键词
        weak_job_keywords = [
            "岗", "工程师", "设计师", "产品经理",
            "实习", "engineer", "developer", "designer", 
            "前端", "后端", "全栈", "运维", "测试", "架构师",
        ]
        
        return any(kw in title_lower for kw in weak_job_keywords)
    
    def analyze_features(self):
        """分析招聘帖和非招聘帖的特征"""
        print("\n" + "=" * 80)
        print("特征分析")
        print("=" * 80)
        
        # 分析标题长度
        job_lengths = [len(p['title']) for p in self.job_posts]
        non_job_lengths = [len(p['title']) for p in self.non_job_posts]
        
        print(f"\n标题长度:")
        print(f"  招聘帖平均长度: {sum(job_lengths)/len(job_lengths):.1f} 字符")
        print(f"  非招聘帖平均长度: {sum(non_job_lengths)/len(non_job_lengths):.1f} 字符")
        
        # 提取高频词
        print(f"\n招聘帖高频词 (Top 30):")
        job_words = self._extract_keywords([p['title'] for p in self.job_posts])
        for word, count in job_words.most_common(30):
            print(f"  {word:15} : {count:3d} 次")
        
        print(f"\n非招聘帖高频词 (Top 30):")
        non_job_words = self._extract_keywords([p['title'] for p in self.non_job_posts])
        for word, count in non_job_words.most_common(30):
            print(f"  {word:15} : {count:3d} 次")
        
        # 找出区分度高的词
        print(f"\n区分度分析:")
        self._analyze_discriminative_words(job_words, non_job_words)
    
    def _extract_keywords(self, titles: List[str]) -> Counter:
        """提取关键词"""
        words = Counter()
        
        for title in titles:
            # 提取中文词（2-4个字）
            chinese_words = re.findall(r'[\u4e00-\u9fff]{2,4}', title)
            words.update(chinese_words)
            
            # 提取英文词
            english_words = re.findall(r'[a-zA-Z]{3,}', title.lower())
            words.update(english_words)
        
        return words
    
    def _analyze_discriminative_words(self, job_words: Counter, non_job_words: Counter):
        """分析区分度高的词"""
        job_total = sum(job_words.values())
        non_job_total = sum(non_job_words.values())
        
        # 计算每个词在两类中的比例差异
        all_words = set(job_words.keys()) | set(non_job_words.keys())
        
        job_indicators = []
        non_job_indicators = []
        
        for word in all_words:
            job_freq = job_words[word] / job_total if job_total > 0 else 0
            non_job_freq = non_job_words[word] / non_job_total if non_job_total > 0 else 0
            
            diff = job_freq - non_job_freq
            
            # 只考虑出现次数较多的词
            if job_words[word] + non_job_words[word] >= 3:
                if diff > 0.01:  # 在招聘帖中更常见
                    job_indicators.append((word, diff, job_words[word], non_job_words[word]))
                elif diff < -0.01:  # 在非招聘帖中更常见
                    non_job_indicators.append((word, -diff, job_words[word], non_job_words[word]))
        
        job_indicators.sort(key=lambda x: x[1], reverse=True)
        non_job_indicators.sort(key=lambda x: x[1], reverse=True)
        
        print(f"\n强招聘指示词 (Top 20):")
        for word, diff, job_count, non_job_count in job_indicators[:20]:
            print(f"  {word:15} | 招聘:{job_count:3d} 非招聘:{non_job_count:3d} | 差异:{diff:.3f}")
        
        print(f"\n强非招聘指示词 (Top 20):")
        for word, diff, job_count, non_job_count in non_job_indicators[:20]:
            print(f"  {word:15} | 招聘:{job_count:3d} 非招聘:{non_job_count:3d} | 差异:{diff:.3f}")
        
        return job_indicators, non_job_indicators
    
    def generate_optimized_rules(self):
        """生成优化后的过滤规则"""
        print("\n" + "=" * 80)
        print("生成优化后的过滤规则")
        print("=" * 80)
        
        # 分析特征
        job_words = self._extract_keywords([p['title'] for p in self.job_posts])
        non_job_words = self._extract_keywords([p['title'] for p in self.non_job_posts])
        
        job_indicators, non_job_indicators = self._analyze_discriminative_words(job_words, non_job_words)
        
        # 生成排除关键词（在非招聘帖中高频出现）
        exclude_keywords = [word for word, diff, job_count, non_job_count in non_job_indicators[:30]
                          if non_job_count >= 5 and non_job_count > job_count * 2]
        
        # 生成强招聘关键词
        strong_job_keywords = [word for word, diff, job_count, non_job_count in job_indicators[:20]
                              if job_count >= 5 and job_count > non_job_count * 3]
        
        # 生成弱招聘关键词
        weak_job_keywords = [word for word, diff, job_count, non_job_count in job_indicators[20:40]
                            if job_count >= 3 and job_count > non_job_count * 2]
        
        print(f"\n建议的排除关键词 ({len(exclude_keywords)} 个):")
        print(f"  {exclude_keywords}")
        
        print(f"\n建议的强招聘关键词 ({len(strong_job_keywords)} 个):")
        print(f"  {strong_job_keywords}")
        
        print(f"\n建议的弱招聘关键词 ({len(weak_job_keywords)} 个):")
        print(f"  {weak_job_keywords}")
        
        # 生成代码
        self._generate_code(exclude_keywords, strong_job_keywords, weak_job_keywords)
    
    def _generate_code(self, exclude_kw, strong_job_kw, weak_job_kw):
        """生成Python代码"""
        code = '''
def _is_job_post(self, title: str) -> bool:
    """判断是否是招聘帖子（自动优化版本）"""
    title_lower = title.lower()
    
    # 强排除关键词 - 基于数据分析自动生成
    strong_exclude_keywords = [
'''
        for kw in exclude_kw:
            code += f'        "{kw}",\n'
        
        code += '''    ]
    if any(kw in title_lower for kw in strong_exclude_keywords):
        return False
    
    # 强招聘关键词 - 基于数据分析自动生成
    strong_job_keywords = [
'''
        for kw in strong_job_kw:
            code += f'        "{kw}",\n'
        
        code += '''    ]
    if any(kw in title_lower for kw in strong_job_keywords):
        return True
    
    # 弱招聘关键词 - 基于数据分析自动生成
    weak_job_keywords = [
'''
        for kw in weak_job_kw:
            code += f'        "{kw}",\n'
        
        code += '''    ]
    
    return any(kw in title_lower for kw in weak_job_keywords)
'''
        
        # 保存代码
        with open('optimized_filter_rules.py', 'w', encoding='utf-8') as f:
            f.write(code)
        
        print(f"\n✓ 优化后的代码已保存到: optimized_filter_rules.py")
    
    def save_results(self):
        """保存分析结果"""
        results = {
            'timestamp': datetime.now().isoformat(),
            'total_posts': len(self.posts),
            'job_posts_count': len(self.job_posts),
            'non_job_posts_count': len(self.non_job_posts),
            'posts': self.posts,
            'job_posts': [p['title'] for p in self.job_posts],
            'non_job_posts': [p['title'] for p in self.non_job_posts],
        }
        
        filename = f'eleduck_analysis_{datetime.now().strftime("%Y%m%d_%H%M%S")}.json'
        with open(filename, 'w', encoding='utf-8') as f:
            json.dump(results, f, ensure_ascii=False, indent=2)
        
        print(f"\n✓ 分析结果已保存到: {filename}")
    
    def show_sample_posts(self):
        """显示样本帖子"""
        print("\n" + "=" * 80)
        print("样本帖子预览")
        print("=" * 80)
        
        print(f"\n招聘帖样本 (前20个):")
        for i, post in enumerate(self.job_posts[:20], 1):
            print(f"  [{i:2d}] {post['title']}")
        
        print(f"\n非招聘帖样本 (前20个):")
        for i, post in enumerate(self.non_job_posts[:20], 1):
            print(f"  [{i:2d}] {post['title']}")


async def main():
    analyzer = EleduckAnalyzer()
    
    # 1. 抓取帖子
    await analyzer.scrape_posts(target_count=500)
    
    # 2. 自动分类
    analyzer.auto_classify()
    
    # 3. 显示样本
    analyzer.show_sample_posts()
    
    # 4. 分析特征
    analyzer.analyze_features()
    
    # 5. 生成优化规则
    analyzer.generate_optimized_rules()
    
    # 6. 保存结果
    analyzer.save_results()
    
    print("\n" + "=" * 80)
    print("分析完成！")
    print("=" * 80)


if __name__ == "__main__":
    asyncio.run(main())
