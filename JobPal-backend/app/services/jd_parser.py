"""
JD Parser Service - 职位描述解析服务

用于将原始 JD 文本拆分成结构化的三个部分：
1. 公司简介
2. 任职要求
3. 岗位职责

同时提取联系方式（邮箱、电话、微信）和学历要求
"""
import re
import base64
from typing import Dict, Optional, Tuple, Set
from loguru import logger
from app.services.ai_service import AIService, AIServiceError
from app.services.contact_extractor import get_contact_extractor
from app.services.education_parser import get_education_parser


class JDParser:
    """JD 解析器，使用 AI 服务拆分 JD 文本"""
    
    # Base64 编码的联系信息模式
    # 匹配看起来像 Base64 的字符串（至少8个字符，以=结尾或纯字母数字+/）
    BASE64_PATTERN = re.compile(r'[A-Za-z0-9+/]{8,}={0,2}')
    
    def __init__(self):
        self.ai_service = AIService()
        self.contact_extractor = get_contact_extractor()
        self.education_parser = get_education_parser()
    
    def _is_valid_base64(self, s: str) -> bool:
        """检查字符串是否是有效的 Base64 编码"""
        try:
            # 长度必须是4的倍数（或者有padding）
            if len(s) % 4 != 0 and not s.endswith('='):
                return False
            # 尝试解码
            decoded = base64.b64decode(s)
            # 解码后应该是可打印的文本
            text = decoded.decode('utf-8')
            # 检查是否是有意义的文本（包含字母、数字、@、.等）
            if len(text) < 3:
                return False
            # 排除明显不是联系信息的内容
            printable_ratio = sum(1 for c in text if c.isprintable()) / len(text)
            return printable_ratio > 0.8
        except:
            return False
    
    def _decode_base64_contacts(self, text: str) -> str:
        """
        解码文本中的 Base64 编码的联系信息。
        
        常见的 Base64 编码联系信息：
        - 邮箱: c2NvdXJnZW4rcGlmQGdtYWlsLmNvbQo= -> scourgen+pif@gmail.com
        - 微信: MTU2MDA3ODU4MzU= -> 15600785835
        
        增强版：支持更多编码格式和 hash 值
        """
        if not text:
            return text
        
        def replace_base64(match):
            encoded = match.group(0)
            # 跳过太短的匹配
            if len(encoded) < 8:
                return encoded
            # 跳过看起来像普通单词的（全小写或全大写且没有数字）
            if encoded.isalpha() and (encoded.islower() or encoded.isupper()):
                return encoded
            
            if self._is_valid_base64(encoded):
                try:
                    decoded = base64.b64decode(encoded).decode('utf-8').strip()
                    # 如果解码结果看起来像联系信息，替换它
                    if '@' in decoded or decoded.isdigit() or re.match(r'^[\w\-_.]+$', decoded):
                        logger.debug(f"解码 Base64: {encoded[:20]}... -> {decoded}")
                        return decoded
                except:
                    pass
            return encoded
        
        # 先解码 Base64
        text = self.BASE64_PATTERN.sub(replace_base64, text)
        
        # 再解码 Cloudflare Email Protection
        # 查找 data-cfemail 属性
        cf_pattern = re.compile(r'data-cfemail="([a-f0-9]+)"')
        for match in cf_pattern.finditer(text):
            encoded = match.group(1)
            try:
                key = int(encoded[:2], 16)
                email = ''.join(
                    chr(int(encoded[i:i+2], 16) ^ key) 
                    for i in range(2, len(encoded), 2)
                )
                if '@' in email and '.' in email:
                    logger.debug(f"解码 Cloudflare email: {encoded[:20]}... -> {email}")
                    # 替换整个 data-cfemail 标签
                    text = text.replace(match.group(0), email)
            except:
                pass
        
        # 移除 [email protected] 占位符
        text = re.sub(r'\[email\s*protected\]', '', text, flags=re.IGNORECASE)
        
        return text
    
    def _get_significant_lines(self, text: str) -> Set[str]:
        """提取文本中有意义的行（去除空行和太短的行）"""
        if not text:
            return set()
        return set(
            line.strip() 
            for line in text.split('\n') 
            if line.strip() and len(line.strip()) > 10
        )
    
    def _remove_duplicate_lines(
        self, 
        requirements: str, 
        responsibilities: str
    ) -> Tuple[str, str]:
        """
        移除任职要求和岗位职责之间的重复行。
        
        如果发现重复内容，根据内容特征决定保留在哪个部分：
        - 包含"需要"、"要求"、"必须"、"熟悉"、"精通"等词的保留在任职要求
        - 包含"负责"、"参与"、"开发"、"设计"等词的保留在岗位职责
        """
        if not requirements or not responsibilities:
            return requirements, responsibilities
        
        req_lines = requirements.split('\n')
        resp_lines = responsibilities.split('\n')
        
        # 找出重复的行
        req_set = set(line.strip() for line in req_lines if line.strip())
        resp_set = set(line.strip() for line in resp_lines if line.strip())
        duplicates = req_set & resp_set
        
        if not duplicates:
            return requirements, responsibilities
        
        logger.warning(f"发现 {len(duplicates)} 行重复内容，正在去重")
        
        # 判断每行应该属于哪个部分的关键词
        requirement_keywords = ['需要', '要求', '必须', '熟悉', '精通', '掌握', '了解', 
                                '学历', '经验', '年以上', '优先', '加分']
        responsibility_keywords = ['负责', '参与', '开发', '设计', '实现', '优化', 
                                   '维护', '搭建', '构建', '推动', '协同']
        
        def should_be_requirement(line: str) -> bool:
            """判断一行是否应该属于任职要求"""
            line_lower = line.lower()
            req_score = sum(1 for kw in requirement_keywords if kw in line_lower)
            resp_score = sum(1 for kw in responsibility_keywords if kw in line_lower)
            return req_score >= resp_score
        
        # 从岗位职责中移除应该属于任职要求的重复行
        # 从任职要求中移除应该属于岗位职责的重复行
        new_req_lines = []
        new_resp_lines = []
        
        for line in req_lines:
            stripped = line.strip()
            if stripped in duplicates:
                if should_be_requirement(stripped):
                    new_req_lines.append(line)
                # 否则跳过（会在岗位职责中保留）
            else:
                new_req_lines.append(line)
        
        for line in resp_lines:
            stripped = line.strip()
            if stripped in duplicates:
                if not should_be_requirement(stripped):
                    new_resp_lines.append(line)
                # 否则跳过（已在任职要求中保留）
            else:
                new_resp_lines.append(line)
        
        return '\n'.join(new_req_lines), '\n'.join(new_resp_lines)
    
    def parse_jd(
        self,
        jd_text: str,
        title: Optional[str] = None
    ) -> Dict[str, Optional[str]]:
        """
        解析 JD 文本，拆分成三个部分
        
        Args:
            jd_text: 完整的 JD 文本
            title: 职位标题（可选，用于日志）
        
        Returns:
            Dict containing:
            - company_intro: 公司简介
            - job_requirements: 任职要求
            - job_responsibilities: 岗位职责
            - parse_success: 是否解析成功
        """
        if not jd_text or not jd_text.strip():
            logger.warning(f"JD 文本为空，跳过解析 | title={title}")
            return {
                "company_intro": None,
                "job_requirements": None,
                "job_responsibilities": None,
                "parse_success": False
            }
        
        try:
            logger.info(f"开始解析 JD | title={title} | length={len(jd_text)}")
            
            # 调用 AI 服务拆分 JD
            result, usage = self.ai_service.split_jd(jd_text)
            
            # 后处理：获取各字段
            company_intro = result.get("company_intro")
            job_requirements = result.get("job_requirements")
            job_responsibilities = result.get("job_responsibilities")
            
            # 后处理：检查并移除重复内容
            if job_requirements and job_responsibilities:
                job_requirements, job_responsibilities = self._remove_duplicate_lines(
                    job_requirements, job_responsibilities
                )
            
            # 后处理：解码 Base64 编码的联系信息和 Cloudflare Email Protection
            if company_intro:
                company_intro = self._decode_base64_contacts(company_intro)
            if job_requirements:
                job_requirements = self._decode_base64_contacts(job_requirements)
            if job_responsibilities:
                job_responsibilities = self._decode_base64_contacts(job_responsibilities)
            
            # 提取联系方式（从完整的 JD 文本中提取）
            decoded_jd = self._decode_base64_contacts(jd_text)
            contacts = self.contact_extractor.extract_all_contacts(decoded_jd)
            
            # 提取学历要求
            education_required = self.education_parser.parse_education_from_jd(
                description=decoded_jd,
                requirements=None,
                job_requirements=job_requirements
            )
            
            # 记录 token 使用情况
            logger.info(
                f"JD 解析完成 | title={title} | "
                f"tokens={usage.get('total_tokens')} | "
                f"success={result.get('parse_success', False)} | "
                f"contacts={bool(any(contacts.values()))} | "
                f"education={education_required}"
            )
            
            # 返回结果（包含联系方式和学历）
            return {
                "company_intro": company_intro,
                "job_requirements": job_requirements,
                "job_responsibilities": job_responsibilities,
                "parse_success": result.get("parse_success", False),
                "education_required": education_required,
                **contacts,  # 添加联系方式字段
            }
            
        except AIServiceError as e:
            logger.error(f"AI 服务错误 | title={title} | error={e.message}")
            return {
                "company_intro": None,
                "job_requirements": None,
                "job_responsibilities": None,
                "parse_success": False,
                "contact_email": None,
                "contact_phone": None,
                "contact_wechat": None,
                "education_required": None,
            }
        except Exception as e:
            logger.error(f"JD 解析异常 | title={title} | error={str(e)}")
            return {
                "company_intro": None,
                "job_requirements": None,
                "job_responsibilities": None,
                "parse_success": False,
                "contact_email": None,
                "contact_phone": None,
                "contact_wechat": None,
                "education_required": None,
            }
    
    def parse_jd_batch(
        self,
        jobs: list[Dict]
    ) -> list[Dict]:
        """
        批量解析 JD
        
        Args:
            jobs: 职位列表，每个职位包含 description 和 title
        
        Returns:
            更新后的职位列表，添加了拆分后的字段
        """
        logger.info(f"开始批量解析 JD | count={len(jobs)}")
        
        success_count = 0
        failed_count = 0
        
        for job in jobs:
            jd_text = job.get("description")
            title = job.get("title", "未知")
            
            if not jd_text:
                logger.debug(f"跳过空 JD | title={title}")
                continue
            
            # 解析 JD
            result = self.parse_jd(jd_text, title)
            
            # 更新职位数据（包含联系方式和学历）
            job["company_intro"] = result["company_intro"]
            job["job_requirements"] = result["job_requirements"]
            job["job_responsibilities"] = result["job_responsibilities"]
            job["contact_email"] = result.get("contact_email")
            job["contact_phone"] = result.get("contact_phone")
            job["contact_wechat"] = result.get("contact_wechat")
            job["education_required"] = result.get("education_required")
            
            if result["parse_success"]:
                success_count += 1
            else:
                failed_count += 1
        
        logger.info(
            f"批量解析完成 | total={len(jobs)} | "
            f"success={success_count} | failed={failed_count}"
        )
        
        return jobs


# 全局单例
_jd_parser_instance = None


def get_jd_parser() -> JDParser:
    """获取 JD 解析器单例"""
    global _jd_parser_instance
    if _jd_parser_instance is None:
        _jd_parser_instance = JDParser()
    return _jd_parser_instance
