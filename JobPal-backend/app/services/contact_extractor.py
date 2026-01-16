"""
Contact Information Extractor - 从职位描述中提取联系方式

支持提取：
1. 邮箱地址（包括 Cloudflare Email Protection 解密）
2. 电话号码（中国大陆、香港、国际号码）
3. 微信号
"""
import re
import base64
from typing import Dict, Optional, List
from loguru import logger


class ContactExtractor:
    """联系方式提取器"""
    
    # 邮箱正则（标准格式）
    EMAIL_PATTERN = re.compile(
        r'\b[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Z|a-z]{2,}\b'
    )
    
    # 电话号码正则（支持多种格式）
    PHONE_PATTERNS = [
        # 中国大陆手机号：13x, 14x, 15x, 16x, 17x, 18x, 19x
        re.compile(r'1[3-9]\d{9}'),
        # 带分隔符的手机号：138-0013-8000, 138 0013 8000
        re.compile(r'1[3-9]\d[\s\-]?\d{4}[\s\-]?\d{4}'),
        # 固定电话：010-12345678, 0755-12345678
        re.compile(r'0\d{2,3}[\s\-]?\d{7,8}'),
        # 国际格式：+86 138 0013 8000
        re.compile(r'\+86[\s\-]?1[3-9]\d[\s\-]?\d{4}[\s\-]?\d{4}'),
        # 香港号码：+852 1234 5678
        re.compile(r'\+852[\s\-]?\d{4}[\s\-]?\d{4}'),
    ]
    
    # 微信号正则（字母开头，6-20位字母数字下划线减号）
    WECHAT_PATTERNS = [
        re.compile(r'(?:微信|WeChat|wechat|wx)[：:]\s*([a-zA-Z][a-zA-Z0-9_-]{5,19})'),
        re.compile(r'(?:微信号|WeChat ID)[：:]\s*([a-zA-Z][a-zA-Z0-9_-]{5,19})'),
        # 独立的微信号（需要更严格的上下文）
        re.compile(r'\b([a-zA-Z][a-zA-Z0-9_-]{5,19})\b(?=\s*(?:加我|联系|咨询))'),
    ]
    
    # Base64 编码的联系信息模式
    BASE64_PATTERN = re.compile(r'[A-Za-z0-9+/]{12,}={0,2}')
    
    # Cloudflare Email Protection 模式
    CF_EMAIL_PATTERN = re.compile(r'data-cfemail="([a-f0-9]+)"')
    CF_EMAIL_TAG_PATTERN = re.compile(r'<a[^>]*class="__cf_email__"[^>]*data-cfemail="([a-f0-9]+)"[^>]*>')
    
    @staticmethod
    def decode_cloudflare_email(encoded: str) -> Optional[str]:
        """
        解码 Cloudflare Email Protection 加密的邮箱
        
        Args:
            encoded: data-cfemail 属性值
            
        Returns:
            解码后的邮箱地址
        """
        try:
            if not encoded or len(encoded) < 4:
                return None
            # 第一个字节是 XOR key
            key = int(encoded[:2], 16)
            # 后续字节与 key 异或
            email = ''.join(
                chr(int(encoded[i:i+2], 16) ^ key) 
                for i in range(2, len(encoded), 2)
            )
            # 验证结果看起来像邮箱
            if '@' in email and '.' in email:
                return email
            return None
        except Exception as e:
            logger.debug(f"Failed to decode Cloudflare email: {encoded}, error: {e}")
            return None
    
    @staticmethod
    def decode_base64_contact(encoded: str) -> Optional[str]:
        """
        尝试解码 Base64 编码的联系信息
        
        Args:
            encoded: Base64 编码的字符串
            
        Returns:
            解码后的联系信息（如果看起来有效）
        """
        try:
            if len(encoded) < 8 or len(encoded) % 4 != 0:
                return None
            
            decoded = base64.b64decode(encoded).decode('utf-8').strip()
            
            # 检查解码结果是否像联系信息
            if '@' in decoded or decoded.isdigit() or re.match(r'^1[3-9]\d{9}$', decoded):
                return decoded
            
            return None
        except Exception:
            return None
    
    def extract_emails(self, text: str) -> List[str]:
        """
        从文本中提取所有邮箱地址
        
        Args:
            text: 待提取的文本
            
        Returns:
            邮箱地址列表（去重）
        """
        if not text:
            return []
        
        emails = set()
        
        # 1. 提取标准格式邮箱
        for match in self.EMAIL_PATTERN.finditer(text):
            email = match.group(0).lower()
            # 过滤明显的假邮箱
            if not any(fake in email for fake in ['example.com', 'test.com', 'domain.com']):
                emails.add(email)
        
        # 2. 解码 Cloudflare Email Protection
        for match in self.CF_EMAIL_PATTERN.finditer(text):
            encoded = match.group(1)
            decoded = self.decode_cloudflare_email(encoded)
            if decoded:
                emails.add(decoded.lower())
                logger.debug(f"Decoded Cloudflare email: {decoded}")
        
        # 3. 尝试解码 Base64 编码的邮箱
        for match in self.BASE64_PATTERN.finditer(text):
            encoded = match.group(0)
            decoded = self.decode_base64_contact(encoded)
            if decoded and '@' in decoded:
                emails.add(decoded.lower())
                logger.debug(f"Decoded Base64 email: {decoded}")
        
        return sorted(list(emails))
    
    def extract_phones(self, text: str) -> List[str]:
        """
        从文本中提取所有电话号码
        
        Args:
            text: 待提取的文本
            
        Returns:
            电话号码列表（去重，标准化格式）
        """
        if not text:
            return []
        
        phones = set()
        
        for pattern in self.PHONE_PATTERNS:
            for match in pattern.finditer(text):
                phone = match.group(0)
                # 标准化：移除空格和短横线
                phone_clean = re.sub(r'[\s\-]', '', phone)
                phones.add(phone_clean)
        
        # 尝试解码 Base64 编码的电话
        for match in self.BASE64_PATTERN.finditer(text):
            encoded = match.group(0)
            decoded = self.decode_base64_contact(encoded)
            if decoded and decoded.isdigit() and len(decoded) >= 10:
                phones.add(decoded)
                logger.debug(f"Decoded Base64 phone: {decoded}")
        
        return sorted(list(phones))
    
    def extract_wechat(self, text: str) -> List[str]:
        """
        从文本中提取微信号
        
        Args:
            text: 待提取的文本
            
        Returns:
            微信号列表（去重）
        """
        if not text:
            return []
        
        wechats = set()
        
        for pattern in self.WECHAT_PATTERNS:
            for match in pattern.finditer(text):
                wechat = match.group(1) if pattern.groups > 0 else match.group(0)
                wechat = wechat.strip()
                # 验证微信号格式
                if re.match(r'^[a-zA-Z][a-zA-Z0-9_-]{5,19}$', wechat):
                    wechats.add(wechat)
        
        return sorted(list(wechats))
    
    def extract_all_contacts(self, text: str) -> Dict[str, Optional[str]]:
        """
        从文本中提取所有联系方式
        
        Args:
            text: 待提取的文本（通常是职位描述）
            
        Returns:
            包含 email, phone, wechat 的字典（取第一个有效值）
        """
        if not text:
            return {
                "contact_email": None,
                "contact_phone": None,
                "contact_wechat": None,
            }
        
        emails = self.extract_emails(text)
        phones = self.extract_phones(text)
        wechats = self.extract_wechat(text)
        
        result = {
            "contact_email": emails[0] if emails else None,
            "contact_phone": phones[0] if phones else None,
            "contact_wechat": wechats[0] if wechats else None,
        }
        
        if any(result.values()):
            logger.info(f"Extracted contacts: email={result['contact_email']}, "
                       f"phone={result['contact_phone']}, wechat={result['contact_wechat']}")
        
        return result


# 全局单例
_contact_extractor_instance = None


def get_contact_extractor() -> ContactExtractor:
    """获取联系方式提取器单例"""
    global _contact_extractor_instance
    if _contact_extractor_instance is None:
        _contact_extractor_instance = ContactExtractor()
    return _contact_extractor_instance
