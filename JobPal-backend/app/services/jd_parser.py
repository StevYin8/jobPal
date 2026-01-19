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
    
    def _manual_split_jd(self, jd_text: str) -> Optional[Dict[str, Optional[str]]]:
        """
        使用正则表达式手动拆分 JD
        
        Args:
            jd_text: 完整的 JD 文本
        
        Returns:
            拆分结果字典，如果无法拆分返回 None
        """
        if not jd_text:
            return None
        
        # 常见的章节标题模式
        section_patterns = {
            "company": [
                r'(?:^|\n)(?:##?\s*)?(?:关于我们|公司简介|公司介绍|About Us|Company|团队介绍)[：:\s]*\n',
                r'(?:^|\n)(?:##?\s*)?(?:我们是|We are)[：:\s]*\n',
            ],
            "requirements": [
                r'(?:^|\n)(?:##?\s*)?(?:任职要求|岗位要求|职位要求|申请要求|Requirements?|Qualifications?)[：:\s]*\n',
                r'(?:^|\n)(?:##?\s*)?(?:我们希望你|你需要|We expect|You should)[：:\s]*\n',
            ],
            "responsibilities": [
                r'(?:^|\n)(?:##?\s*)?(?:岗位职责|工作职责|工作内容|职责描述|Responsibilities?|Job Description)[：:\s]*\n',
                r'(?:^|\n)(?:##?\s*)?(?:你将|你会|You will)[：:\s]*\n',
            ],
        }
        
        # 尝试找到各个章节的位置
        sections = {}
        for section_name, patterns in section_patterns.items():
            for pattern in patterns:
                match = re.search(pattern, jd_text, re.IGNORECASE | re.MULTILINE)
                if match:
                    sections[section_name] = match.end()
                    break
        
        # 如果找不到足够的章节标题，返回 None
        if len(sections) < 2:
            logger.debug("手动拆分失败：找不到足够的章节标题")
            return None
        
        # 按位置排序
        sorted_sections = sorted(sections.items(), key=lambda x: x[1])
        
        # 提取各个章节的内容
        result = {
            "company_intro": None,
            "job_requirements": None,
            "job_responsibilities": None,
        }
        
        for i, (section_name, start_pos) in enumerate(sorted_sections):
            # 确定结束位置
            if i < len(sorted_sections) - 1:
                end_pos = sorted_sections[i + 1][1]
            else:
                end_pos = len(jd_text)
            
            # 提取内容
            content = jd_text[start_pos:end_pos].strip()
            
            # 映射到结果字段
            if section_name == "company":
                result["company_intro"] = content
            elif section_name == "requirements":
                result["job_requirements"] = content
            elif section_name == "responsibilities":
                result["job_responsibilities"] = content
        
        # 如果没有公司简介，尝试提取开头部分
        if not result["company_intro"] and sorted_sections:
            first_section_pos = sorted_sections[0][1]
            if first_section_pos > 50:  # 如果第一个章节前有足够的内容
                intro_text = jd_text[:first_section_pos].strip()
                # 检查是否包含公司相关信息
                if any(kw in intro_text for kw in ["公司", "团队", "我们", "Company", "We", "关于"]):
                    result["company_intro"] = intro_text
        
        # 验证结果
        if not result["job_requirements"] and not result["job_responsibilities"]:
            logger.debug("手动拆分失败：没有提取到要求或职责")
            return None
        
        logger.debug(f"手动拆分成功：company={bool(result['company_intro'])}, "
                    f"requirements={bool(result['job_requirements'])}, "
                    f"responsibilities={bool(result['job_responsibilities'])}")
        
        return result
    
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
    
    def _remove_contact_info_from_text(self, text: str, contacts: Dict[str, Optional[str]]) -> str:
        """
        从文本中移除联系方式信息
        
        Args:
            text: 原始文本
            contacts: 提取出的联系方式字典
        
        Returns:
            移除联系方式后的文本
        """
        if not text:
            return text
        
        result = text
        
        # 移除邮箱
        if contacts.get("contact_email"):
            email = contacts["contact_email"]
            result = result.replace(email, "")
        
        # 移除电话
        if contacts.get("contact_phone"):
            phone = contacts["contact_phone"]
            # 移除各种格式的电话号码
            result = result.replace(phone, "")
            # 也移除带分隔符的版本
            phone_with_space = re.sub(r'(\d{3})(\d{4})(\d{4})', r'\1 \2 \3', phone)
            phone_with_dash = re.sub(r'(\d{3})(\d{4})(\d{4})', r'\1-\2-\3', phone)
            result = result.replace(phone_with_space, "")
            result = result.replace(phone_with_dash, "")
        
        # 移除微信
        if contacts.get("contact_wechat"):
            wechat = contacts["contact_wechat"]
            result = result.replace(wechat, "")
            # 移除"微信：xxx"这样的模式
            result = re.sub(rf'(?:微信|WeChat|wechat|wx)[：:]\s*{re.escape(wechat)}', '', result, flags=re.IGNORECASE)
        
        # 移除常见的联系方式标签
        result = re.sub(r'(?:联系方式|联系我们|联系人|Contact)[：:]\s*', '', result, flags=re.IGNORECASE)
        result = re.sub(r'(?:邮箱|Email|E-mail)[：:]\s*', '', result, flags=re.IGNORECASE)
        result = re.sub(r'(?:电话|手机|Tel|Phone)[：:]\s*', '', result, flags=re.IGNORECASE)
        
        # 清理多余的空行和空格
        result = re.sub(r'\n\s*\n\s*\n', '\n\n', result)  # 多个空行变成两个
        result = result.strip()
        
        return result
    
    def _extract_and_remove_address(self, text: str) -> Tuple[Optional[str], str]:
        """
        从文本中提取并移除地址信息
        
        Args:
            text: 原始文本
        
        Returns:
            (提取的地址, 移除地址后的文本)
        """
        if not text:
            return None, text
        
        # 地址模式
        address_patterns = [
            # 工作地点/工作地址（新增）
            r'(?:工作地点|工作地址|办公地点|办公地址|公司地址|地址|Address)[：:]\s*([^()\n]{3,100}?)(?:\s*\(|$|\n)',
            # 完整地址：省市区街道门牌号
            r'(?:地址|办公地址|公司地址|Address)[：:]\s*([^\n]{10,100})',
            # 详细地址模式
            r'((?:北京|上海|深圳|广州|杭州|成都|南京|武汉|西安|苏州|天津|重庆|厦门|青岛|长沙|郑州|合肥|佛山|东莞|珠海|宁波|无锡|大连|沈阳|济南|福州|昆明|贵阳|海口|三亚)(?:市)?[^\n]{5,80}(?:号|楼|层|室|座|栋|区|园|中心|大厦|广场|科技园))',
            # Base 在某地某地址
            r'(?:base|Base|BASE)\s*(?:在|于|:|：)\s*([^\n]{10,80})',
        ]
        
        address = None
        result = text
        
        for pattern in address_patterns:
            match = re.search(pattern, text)
            if match:
                address = match.group(1).strip()
                # 从文本中移除
                result = result.replace(match.group(0), "")
                break
        
        # 清理多余的空行
        result = re.sub(r'\n\s*\n\s*\n', '\n\n', result)
        result = result.strip()
        
        return address, result
    
    def _extract_and_remove_benefits(self, text: str) -> Tuple[Optional[str], str]:
        """
        从文本中提取并移除福利待遇信息
        
        Args:
            text: 原始文本
        
        Returns:
            (提取的福利待遇, 移除福利后的文本)
        """
        if not text:
            return None, text
        
        # 福利待遇章节标题模式
        benefits_section_patterns = [
            r'(?:^|\n)(?:##?\s*)?(?:福利待遇|公司福利|员工福利|Benefits?|Perks?)[：:\s]*\n',
            r'(?:^|\n)(?:##?\s*)?(?:我们提供|We offer)[：:\s]*\n',
        ]
        
        benefits = None
        result = text
        
        # 尝试找到福利章节
        for pattern in benefits_section_patterns:
            match = re.search(pattern, text, re.IGNORECASE | re.MULTILINE)
            if match:
                start_pos = match.end()
                
                # 找到下一个章节的开始位置（或文本结束）
                next_section_patterns = [
                    r'\n(?:##?\s*)?(?:关于我们|公司简介|岗位职责|任职要求|工作内容|联系方式|申请方式)',
                    r'\n(?:##?\s*)?(?:About|Responsibilities|Requirements|Contact)',
                ]
                
                end_pos = len(text)
                for next_pattern in next_section_patterns:
                    next_match = re.search(next_pattern, text[start_pos:], re.IGNORECASE)
                    if next_match:
                        end_pos = start_pos + next_match.start()
                        break
                
                # 提取福利内容
                benefits = text[start_pos:end_pos].strip()
                
                # 从文本中移除整个福利章节（包括标题）
                result = text[:match.start()] + text[end_pos:]
                break
        
        # 如果没有找到章节，尝试识别福利关键词行
        if not benefits:
            benefit_keywords = [
                '五险一金', '六险一金', '五险二金', '七险一金',
                '年终奖', '13薪', '14薪', '15薪', '16薪',
                '股票期权', '期权', '股权激励',
                '弹性工作', '弹性上下班', '不打卡', '远程办公',
                '带薪年假', '年假', '病假', '产假', '陪产假',
                '下午茶', '零食', '健身房', '团建', '旅游',
                '补充医疗', '商业保险', '体检',
                '餐补', '交通补贴', '通讯补贴', '住房补贴',
                '培训', '学习基金', '技术大会',
                '扁平管理', '技术氛围',
            ]
            
            benefit_lines = []
            lines = text.split('\n')
            
            for i, line in enumerate(lines):
                line_stripped = line.strip()
                # 检查是否包含福利关键词
                if any(kw in line_stripped for kw in benefit_keywords):
                    benefit_lines.append(line_stripped)
                    # 从原文中移除这一行
                    lines[i] = ""
            
            if benefit_lines:
                benefits = '\n'.join(benefit_lines)
                result = '\n'.join(line for line in lines if line.strip())
        
        # 清理多余的空行
        result = re.sub(r'\n\s*\n\s*\n', '\n\n', result)
        result = result.strip()
        
        return benefits, result
    
    def parse_jd(
        self,
        jd_text: str,
        title: Optional[str] = None
    ) -> Dict[str, Optional[str]]:
        """
        解析 JD 文本，拆分成三个部分
        
        注意：description 字段保持完整不变，只提取结构化字段
        
        Args:
            jd_text: 完整的 JD 文本
            title: 职位标题（可选，用于日志）
        
        Returns:
            Dict containing:
            - company_intro: 公司简介（已移除联系方式、地址和福利）
            - job_requirements: 任职要求
            - job_responsibilities: 岗位职责
            - parse_success: 是否解析成功
            - contact_email: 邮箱
            - contact_phone: 电话
            - contact_wechat: 微信
            - company_address: 公司地址
            - benefits: 福利待遇
            - education_required: 学历要求
            
        注意：原始 description 不会被修改，保持完整
        """
        if not jd_text or not jd_text.strip():
            logger.warning(f"JD 文本为空，跳过解析 | title={title}")
            return {
                "company_intro": None,
                "job_requirements": None,
                "job_responsibilities": None,
                "parse_success": False,
                "contact_email": None,
                "contact_phone": None,
                "contact_wechat": None,
                "company_address": None,
                "benefits": None,
                "education_required": None,
            }
        
        try:
            logger.info(f"开始解析 JD | title={title} | length={len(jd_text)}")
            
            # 先解码 Base64 和 Cloudflare Email Protection
            decoded_jd = self._decode_base64_contacts(jd_text)
            
            # 提取联系方式（从完整的 JD 文本中提取）
            contacts = self.contact_extractor.extract_all_contacts(decoded_jd)
            
            # 提取地址
            company_address, _ = self._extract_and_remove_address(decoded_jd)
            
            # 提取福利待遇
            benefits, _ = self._extract_and_remove_benefits(decoded_jd)
            
            # 尝试使用正则表达式手动拆分
            manual_split = self._manual_split_jd(decoded_jd)
            
            # 如果手动拆分失败或结果不完整，使用 AI 拆分
            if not manual_split or not all([
                manual_split.get("job_requirements"),
                manual_split.get("job_responsibilities")
            ]):
                logger.info(f"手动拆分失败或不完整，使用 AI 拆分 | title={title}")
                # 调用 AI 服务拆分 JD
                result, usage = self.ai_service.split_jd(decoded_jd)
                
                # 记录 token 使用情况
                logger.info(
                    f"AI 拆分完成 | title={title} | "
                    f"tokens={usage.get('total_tokens')} | "
                    f"success={result.get('parse_success', False)}"
                )
            else:
                logger.info(f"手动拆分成功 | title={title}")
                result = manual_split
                result["parse_success"] = True
            
            # 后处理：获取各字段
            company_intro = result.get("company_intro")
            job_requirements = result.get("job_requirements")
            job_responsibilities = result.get("job_responsibilities")
            
            # 后处理：检查并移除重复内容
            if job_requirements and job_responsibilities:
                job_requirements, job_responsibilities = self._remove_duplicate_lines(
                    job_requirements, job_responsibilities
                )
            
            # 从公司简介中移除联系方式、地址和福利
            if company_intro:
                # 移除联系方式
                company_intro = self._remove_contact_info_from_text(company_intro, contacts)
                # 移除地址
                _, company_intro = self._extract_and_remove_address(company_intro)
                # 移除福利
                _, company_intro = self._extract_and_remove_benefits(company_intro)
            
            # 提取学历要求
            education_required = self.education_parser.parse_education_from_jd(
                description=decoded_jd,
                requirements=None,
                job_requirements=job_requirements
            )
            
            # 记录提取结果
            logger.info(
                f"JD 解析完成 | title={title} | "
                f"success={result.get('parse_success', False)} | "
                f"contacts={bool(any(contacts.values()))} | "
                f"address={bool(company_address)} | "
                f"benefits={bool(benefits)} | "
                f"education={education_required}"
            )
            
            # 返回结果（包含联系方式、地址、福利和学历）
            # 注意：不返回修改后的 description，保持原始 JD 完整
            return {
                "company_intro": company_intro,
                "job_requirements": job_requirements,
                "job_responsibilities": job_responsibilities,
                "parse_success": result.get("parse_success", False),
                "education_required": education_required,
                "company_address": company_address,
                "benefits": benefits,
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
                "company_address": None,
                "benefits": None,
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
                "company_address": None,
                "benefits": None,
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
