"""
City Extractor - 从职位描述中提取城市信息

支持：
1. 提取多个城市（最多5个）
2. 识别国内外城市
3. 处理各种城市表达格式
"""
import re
from typing import List, Optional, Set
from loguru import logger


class CityExtractor:
    """城市提取器"""
    
    # 中国主要城市列表
    CHINA_CITIES = {
        "北京", "上海", "深圳", "广州", "杭州", "成都", "南京", "武汉", "西安", "苏州",
        "天津", "重庆", "厦门", "青岛", "长沙", "郑州", "合肥", "佛山", "东莞", "珠海",
        "宁波", "无锡", "大连", "沈阳", "济南", "福州", "昆明", "贵阳", "海口", "三亚",
        "石家庄", "太原", "呼和浩特", "哈尔滨", "长春", "南昌", "南宁", "兰州", "西宁",
        "银川", "乌鲁木齐", "拉萨", "香港", "澳门", "台北", "高雄"
    }
    
    # 地标到城市的映射
    LANDMARK_TO_CITY = {
        "陆家嘴": "上海", "浦东": "上海", "张江": "上海", "徐汇": "上海", "静安": "上海",
        "中关村": "北京", "望京": "北京", "国贸": "北京", "西二旗": "北京", "五道口": "北京",
        "南山": "深圳", "福田": "深圳", "科技园": "深圳", "宝安": "深圳",
        "天河": "广州", "珠江新城": "广州",
        "西湖": "杭州", "滨江": "杭州", "余杭": "杭州",
    }
    
    # 国际城市（格式：城市-国家）
    INTERNATIONAL_CITIES = {
        # 日本
        "东京": "日本-东京", "tokyo": "日本-东京",
        "大阪": "日本-大阪", "osaka": "日本-大阪",
        # 新加坡
        "新加坡": "新加坡", "singapore": "新加坡",
        # 美国
        "纽约": "美国-纽约", "new york": "美国-纽约", "nyc": "美国-纽约",
        "旧金山": "美国-旧金山", "san francisco": "美国-旧金山", "sf": "美国-旧金山",
        "洛杉矶": "美国-洛杉矶", "los angeles": "美国-洛杉矶", "la": "美国-洛杉矶",
        "西雅图": "美国-西雅图", "seattle": "美国-西雅图",
        "硅谷": "美国-硅谷", "silicon valley": "美国-硅谷",
        # 英国
        "伦敦": "英国-伦敦", "london": "英国-伦敦",
        # 加拿大
        "多伦多": "加拿大-多伦多", "toronto": "加拿大-多伦多",
        "温哥华": "加拿大-温哥华", "vancouver": "加拿大-温哥华",
        # 澳大利亚
        "悉尼": "澳大利亚-悉尼", "sydney": "澳大利亚-悉尼",
        "墨尔本": "澳大利亚-墨尔本", "melbourne": "澳大利亚-墨尔本",
        # 欧洲
        "阿姆斯特丹": "荷兰-阿姆斯特丹", "amsterdam": "荷兰-阿姆斯特丹",
        "柏林": "德国-柏林", "berlin": "德国-柏林",
        "巴黎": "法国-巴黎", "paris": "法国-巴黎",
    }
    
    # 城市分隔符模式
    CITY_SEPARATOR_PATTERN = re.compile(r'[/／|｜、,，]')
    
    def extract_cities_from_text(self, text: str, max_cities: int = 5) -> List[str]:
        """
        从文本中提取城市列表
        
        Args:
            text: 待提取的文本
            max_cities: 最多返回的城市数量
            
        Returns:
            城市列表（去重，最多 max_cities 个）
        """
        if not text:
            return []
        
        cities = []
        text_lower = text.lower()
        
        # 1. 优先查找明确的城市列表模式
        # 例如："北京/上海/深圳" "工作地点：北京、上海、广州"
        city_list_patterns = [
            r'(?:工作)?(?:地点|城市|坐标)[：:]\s*([^\n]+)',
            r'(?:base|BASE)[：:]\s*([^\n]+)',
            r'(?:地点|城市)[：:]\s*([^\n]+)',
        ]
        
        for pattern in city_list_patterns:
            match = re.search(pattern, text)
            if match:
                location_text = match.group(1)
                # 拆分城市列表
                extracted = self._parse_city_list(location_text)
                if extracted:
                    cities.extend(extracted)
                    if len(cities) >= max_cities:
                        return cities[:max_cities]
        
        # 2. 查找地标（可以推断城市）
        for landmark, city in self.LANDMARK_TO_CITY.items():
            if landmark in text and city not in cities:
                cities.append(city)
                if len(cities) >= max_cities:
                    return cities[:max_cities]
        
        # 3. 直接匹配中国城市
        for city in self.CHINA_CITIES:
            if city in text and city not in cities:
                cities.append(city)
                if len(cities) >= max_cities:
                    return cities[:max_cities]
        
        # 4. 匹配国际城市
        for city_key, city_value in self.INTERNATIONAL_CITIES.items():
            if city_key in text_lower and city_value not in cities:
                cities.append(city_value)
                if len(cities) >= max_cities:
                    return cities[:max_cities]
        
        return cities[:max_cities]
    
    def _parse_city_list(self, location_text: str) -> List[str]:
        """
        解析城市列表文本
        
        例如：
        - "北京/上海/深圳" -> ["北京", "上海", "深圳"]
        - "北京、上海、广州" -> ["北京", "上海", "广州"]
        - "北京 or 上海" -> ["北京", "上海"]
        
        Args:
            location_text: 包含城市列表的文本
            
        Returns:
            城市列表
        """
        if not location_text:
            return []
        
        cities = []
        
        # 清理文本
        location_text = location_text.strip()
        # 移除括号内容
        location_text = re.sub(r'[（(][^）)]*[）)]', '', location_text)
        
        # 按分隔符拆分
        parts = self.CITY_SEPARATOR_PATTERN.split(location_text)
        
        # 也处理 "or" "或" 分隔
        new_parts = []
        for part in parts:
            sub_parts = re.split(r'\s+(?:or|或|和)\s+', part, flags=re.IGNORECASE)
            new_parts.extend(sub_parts)
        parts = new_parts
        
        for part in parts:
            part = part.strip()
            if not part:
                continue
            
            # 检查是否是已知城市
            if part in self.CHINA_CITIES:
                cities.append(part)
                continue
            
            # 检查是否包含已知城市
            found = False
            for city in self.CHINA_CITIES:
                if city in part:
                    cities.append(city)
                    found = True
                    break
            
            if found:
                continue
            
            # 检查国际城市
            part_lower = part.lower()
            for city_key, city_value in self.INTERNATIONAL_CITIES.items():
                if city_key in part_lower:
                    cities.append(city_value)
                    break
        
        # 去重，保持顺序
        seen = set()
        unique_cities = []
        for city in cities:
            if city not in seen:
                seen.add(city)
                unique_cities.append(city)
        
        return unique_cities
    
    def extract_cities_from_title_and_description(
        self,
        title: str,
        description: Optional[str] = None,
        max_cities: int = 5
    ) -> List[str]:
        """
        从标题和描述中提取城市
        
        优先级：描述 > 标题
        
        Args:
            title: 职位标题
            description: 职位描述
            max_cities: 最多返回的城市数量
            
        Returns:
            城市列表
        """
        cities = []
        
        # 先从描述中提取（更准确）
        if description:
            cities = self.extract_cities_from_text(description, max_cities)
        
        # 如果描述中没找到，再从标题中提取
        if not cities and title:
            cities = self.extract_cities_from_text(title, max_cities)
        
        if cities:
            logger.debug(f"Extracted cities: {cities}")
        
        return cities


# 全局单例
_city_extractor_instance = None


def get_city_extractor() -> CityExtractor:
    """获取城市提取器单例"""
    global _city_extractor_instance
    if _city_extractor_instance is None:
        _city_extractor_instance = CityExtractor()
    return _city_extractor_instance
