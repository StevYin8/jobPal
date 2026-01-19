# 薪资解析逻辑问题分析

## 当前实现分析

### 代码位置
`app/services/scraper/base.py` - `parse_salary()` 方法

### 支持的格式

```python
# ✅ 已支持
"15-25k"           → (15000, 25000, 12)
"15k-25k"          → (15000, 25000, 12)
"15-25k·14薪"      → (15000, 25000, 14)
"1.5w-2.5w"        → (15000, 25000, 12)
"1.5万-2.5万"      → (15000, 25000, 12)
"25k"              → (25000, 25000, 12)
"2.5w"             → (25000, 25000, 12)
"面议"             → (None, None, 12)
```

## 🔴 发现的问题

### 问题 1: 年薪格式未正确处理 ❌

**测试案例：**
```python
"20-40万/年"  # 期望：(200000, 400000, 12)
"年薪30-50万"  # 期望：(300000, 500000, 12)
```

**当前逻辑：**
```python
w_pattern = re.search(r'(\d+(?:\.\d+)?)\s*[w万]\s*[-~至到]\s*(\d+(?:\.\d+)?)\s*[w万]', salary_str)
```

**问题：**
- ❌ 没有区分年薪和月薪
- ❌ "20-40万/年" 会被解析为 200000-400000 **月薪**（错误！）
- ❌ 应该除以 12 转换为月薪

**影响：**
- 年薪被当作月薪存储
- 数据错误，薪资虚高 12 倍

### 问题 2: 缺少常见格式支持 ⚠️

**未支持的格式：**

```python
# ❌ 带单位的范围
"15-25K/月"        # 明确月薪
"20-40万/年"       # 明确年薪
"15-25k·13薪"      # 已支持

# ❌ 带空格的格式
"15 - 25k"         # 空格较多
"15 k - 25 k"      # 单位前有空格

# ❌ 中文数字
"一万五到两万五"    # 中文表达
"15k至25k"         # 使用"至"

# ❌ 只有最低薪资
"15k起"            # 起薪
"15k以上"          # 最低要求

# ❌ 带币种
"$50k-$80k"        # 美元
"€40k-€60k"        # 欧元
"HK$20k-30k"       # 港币

# ❌ 带加号
"15k+"             # 15k 以上
"20-30k+奖金"      # 已部分支持（会忽略+奖金）

# ❌ 税前/税后
"15-25k税前"       # 税前薪资
"12-20k到手"       # 税后薪资
```

### 问题 3: 正则表达式不够健壮 ⚠️

**当前问题：**

```python
# 问题 1: k_pattern 太宽松
k_pattern = re.search(r'(\d+(?:\.\d+)?)\s*k?\s*[-~至到]\s*(\d+(?:\.\d+)?)\s*k', salary_str)
```

**可能的误匹配：**
```python
"工作3-5年经验"     # 可能匹配到 3-5
"需要10-20人"       # 可能匹配到 10-20
"版本1.5-2.5"       # 可能匹配到 1.5-2.5
```

### 问题 4: 缺少币种识别 ❌

**当前：** 默认所有薪资都是人民币

**问题：**
```python
"$50k-$80k"        # 美元，应该标记为 USD
"€40k-€60k"        # 欧元，应该标记为 EUR
"HK$20k-30k"       # 港币，应该标记为 HKD
```

### 问题 5: 缺少薪资类型识别 ⚠️

**当前：** 统一存储为月薪，但没有记录原始类型

**问题：**
- 年薪转换为月薪后，丢失了原始信息
- 用户不知道是年薪还是月薪

### 问题 6: 边界情况处理不足 ⚠️

**未处理的情况：**

```python
# 1. 薪资范围不合理
"50-20k"           # 最小值 > 最大值
"0-10k"            # 最小值为 0
"1000k-2000k"      # 数值过大（百万月薪？）

# 2. 格式混乱
"15k-2.5w"         # 单位不统一
"15-25"            # 缺少单位
"k15-k25"          # 单位位置错误

# 3. 多个薪资
"初级15-20k，高级25-35k"  # 多个薪资范围
```

## 🟡 改进方案

### 方案 1: 修复年薪/月薪问题（必须）

```python
def parse_salary(salary_str: Optional[str]) -> tuple[Optional[int], Optional[int], int]:
    if not salary_str:
        return None, None, 12
    
    import re
    
    salary_min = None
    salary_max = None
    months = 12
    is_annual = False  # 标记是否为年薪
    
    salary_str = salary_str.strip().lower()
    
    # 检查是否为年薪
    if any(keyword in salary_str for keyword in ['年薪', '/年', '每年', 'annual', 'per year']):
        is_annual = True
    
    # 提取薪资月数
    months_match = re.search(r'(\d+)\s*薪', salary_str)
    if months_match:
        months = int(months_match.group(1))
    
    # ... 原有的解析逻辑 ...
    
    # 如果是年薪，转换为月薪
    if is_annual and salary_min and salary_max:
        salary_min = salary_min // 12
        salary_max = salary_max // 12
    
    return salary_min, salary_max, months
```

### 方案 2: 增加更多格式支持

```python
# 1. 支持"起"、"以上"
起薪_pattern = re.search(r'(\d+(?:\.\d+)?)\s*[kKwW万]?\s*(?:起|以上|\+)', salary_str)
if 起薪_pattern:
    salary_min = parse_value(起薪_pattern.group(1))
    salary_max = None  # 或者设置为 salary_min * 1.5

# 2. 支持"至"
至_pattern = re.search(r'(\d+(?:\.\d+)?)\s*[kK]?\s*至\s*(\d+(?:\.\d+)?)\s*[kK]', salary_str)

# 3. 支持税前/税后标记
if '税前' in salary_str:
    # 标记为税前
    pass
elif '到手' in salary_str or '税后' in salary_str:
    # 标记为税后
    pass
```

### 方案 3: 增加币种识别

```python
def detect_currency(salary_str: str) -> str:
    """识别币种"""
    if '$' in salary_str:
        if 'hk' in salary_str.lower() or '港' in salary_str:
            return 'HKD'
        elif 'sg' in salary_str.lower() or '新' in salary_str:
            return 'SGD'
        else:
            return 'USD'
    elif '€' in salary_str or 'eur' in salary_str.lower():
        return 'EUR'
    elif '£' in salary_str or 'gbp' in salary_str.lower():
        return 'GBP'
    elif '¥' in salary_str or 'jpy' in salary_str.lower():
        return 'JPY'
    else:
        return 'CNY'
```

### 方案 4: 增加验证逻辑

```python
def validate_salary(salary_min: int, salary_max: int) -> bool:
    """验证薪资是否合理"""
    if salary_min is None or salary_max is None:
        return True
    
    # 1. 最小值不能大于最大值
    if salary_min > salary_max:
        return False
    
    # 2. 薪资不能为负数或 0
    if salary_min <= 0 or salary_max <= 0:
        return False
    
    # 3. 月薪不应超过 100 万（可能是年薪误判）
    if salary_max > 1000000:
        return False
    
    # 4. 薪资范围不应过大（超过 5 倍）
    if salary_max > salary_min * 5:
        return False
    
    return True
```

### 方案 5: 改进正则表达式

```python
# 更严格的 k 格式匹配
k_pattern = re.search(
    r'(?:薪资|薪酬|工资|月薪|年薪)?[:：]?\s*'  # 可选的薪资关键词
    r'(\d+(?:\.\d+)?)\s*[kK]?\s*'              # 最小值
    r'[-~至到]\s*'                              # 分隔符
    r'(\d+(?:\.\d+)?)\s*[kK]'                  # 最大值（必须有 k）
    r'(?:/月|/年)?',                            # 可选的单位
    salary_str
)

# 避免误匹配：要求前后有边界
k_pattern = re.search(
    r'(?:^|[^\d])(\d+(?:\.\d+)?)\s*k?\s*[-~至到]\s*(\d+(?:\.\d+)?)\s*k(?:[^\d]|$)',
    salary_str
)
```

## 🟢 推荐的完整实现

```python
@staticmethod
def parse_salary(salary_str: Optional[str]) -> tuple[Optional[int], Optional[int], int, str]:
    """
    Parse salary string to (min, max, months, currency).
    
    Returns:
        Tuple of (salary_min, salary_max, salary_months, currency)
    """
    if not salary_str:
        return None, None, 12, 'CNY'
    
    import re
    
    salary_min = None
    salary_max = None
    months = 12
    currency = 'CNY'
    is_annual = False
    
    # Clean up
    original_str = salary_str
    salary_str = salary_str.strip()
    salary_str_lower = salary_str.lower()
    
    # 1. 检查"面议"
    if any(kw in salary_str_lower for kw in ['面议', 'negotiable', '待遇面议']):
        return None, None, 12, currency
    
    # 2. 识别币种
    currency = detect_currency(salary_str)
    
    # 3. 识别是否为年薪
    if any(kw in salary_str_lower for kw in ['年薪', '/年', '每年', 'annual', 'per year', 'per annum']):
        is_annual = True
    
    # 4. 提取薪资月数
    months_match = re.search(r'(\d+)\s*薪', salary_str)
    if months_match:
        months = int(months_match.group(1))
    
    # 5. 尝试各种格式（按优先级）
    
    # 5.1 K 格式：15-25k, 15k-25k
    k_pattern = re.search(
        r'(\d+(?:\.\d+)?)\s*[kK]?\s*[-~至到]\s*(\d+(?:\.\d+)?)\s*[kK]',
        salary_str_lower
    )
    if k_pattern:
        salary_min = int(float(k_pattern.group(1)) * 1000)
        salary_max = int(float(k_pattern.group(2)) * 1000)
    
    # 5.2 万元格式：1.5w-2.5w, 20-40万
    if not salary_min:
        w_pattern = re.search(
            r'(\d+(?:\.\d+)?)\s*[wW万]?\s*[-~至到]\s*(\d+(?:\.\d+)?)\s*[wW万]',
            salary_str
        )
        if w_pattern:
            salary_min = int(float(w_pattern.group(1)) * 10000)
            salary_max = int(float(w_pattern.group(2)) * 10000)
    
    # 5.3 单一值：25k, 2.5w
    if not salary_min:
        single_k = re.search(r'(\d+(?:\.\d+)?)\s*[kK]', salary_str_lower)
        if single_k:
            value = int(float(single_k.group(1)) * 1000)
            salary_min = salary_max = value
        else:
            single_w = re.search(r'(\d+(?:\.\d+)?)\s*[wW万]', salary_str)
            if single_w:
                value = int(float(single_w.group(1)) * 10000)
                salary_min = salary_max = value
    
    # 5.4 起薪格式：15k起, 15k+
    if not salary_min:
        起薪_pattern = re.search(r'(\d+(?:\.\d+)?)\s*[kK]\s*(?:起|以上|\+)', salary_str_lower)
        if 起薪_pattern:
            salary_min = int(float(起薪_pattern.group(1)) * 1000)
            salary_max = None  # 不设上限
    
    # 6. 年薪转月薪
    if is_annual and salary_min and salary_max:
        salary_min = salary_min // 12
        salary_max = salary_max // 12
    
    # 7. 验证
    if salary_min and salary_max:
        if not validate_salary(salary_min, salary_max):
            logger.warning(f"Invalid salary range: {original_str} -> {salary_min}-{salary_max}")
            return None, None, 12, currency
    
    return salary_min, salary_max, months, currency


def detect_currency(salary_str: str) -> str:
    """识别币种"""
    salary_lower = salary_str.lower()
    
    if '$' in salary_str:
        if 'hk' in salary_lower or '港' in salary_str:
            return 'HKD'
        elif 'sg' in salary_lower or '新' in salary_str:
            return 'SGD'
        else:
            return 'USD'
    elif '€' in salary_str or 'eur' in salary_lower:
        return 'EUR'
    elif '£' in salary_str or 'gbp' in salary_lower:
        return 'GBP'
    elif '¥' in salary_str and 'jpy' in salary_lower:
        return 'JPY'
    else:
        return 'CNY'


def validate_salary(salary_min: int, salary_max: int) -> bool:
    """验证薪资是否合理"""
    if salary_min is None or salary_max is None:
        return True
    
    # 最小值不能大于最大值
    if salary_min > salary_max:
        return False
    
    # 薪资不能为负数或 0
    if salary_min <= 0 or salary_max <= 0:
        return False
    
    # 月薪不应超过 100 万（可能是年薪误判）
    if salary_max > 1000000:
        return False
    
    # 薪资范围不应过大（超过 10 倍）
    if salary_max > salary_min * 10:
        return False
    
    return True
```

## 📊 优先级建议

### 🔴 必须修复（P0）
1. **年薪/月薪区分** - 当前会导致数据错误
2. **验证逻辑** - 防止明显错误的数据

### 🟡 建议添加（P1）
3. **更多格式支持** - 提高覆盖率
4. **币种识别** - 支持海外职位

### 🟢 可选优化（P2）
5. **税前/税后标记** - 用户体验提升
6. **薪资类型字段** - 保留原始信息

## 🧪 测试建议

创建完整的测试用例：

```python
test_cases = [
    # 基本格式
    ("15-25k", (15000, 25000, 12, 'CNY')),
    ("15-25k·14薪", (15000, 25000, 14, 'CNY')),
    
    # 年薪格式（重要！）
    ("20-40万/年", (16667, 33333, 12, 'CNY')),  # 200000/12, 400000/12
    ("年薪30-50万", (25000, 41667, 12, 'CNY')),
    
    # 币种
    ("$50k-$80k", (50000, 80000, 12, 'USD')),
    ("HK$20k-30k", (20000, 30000, 12, 'HKD')),
    
    # 边界情况
    ("15k起", (15000, None, 12, 'CNY')),
    ("面议", (None, None, 12, 'CNY')),
    
    # 应该拒绝的
    ("50-20k", (None, None, 12, 'CNY')),  # 无效范围
    ("工作3-5年", (None, None, 12, 'CNY')),  # 不是薪资
]
```

## 总结

**当前最严重的问题：**
1. ❌ 年薪被当作月薪存储（数据错误）
2. ⚠️  缺少验证逻辑（可能存储错误数据）
3. ⚠️  格式支持不够全面（覆盖率低）

**建议：**
1. **立即修复** 年薪/月薪问题
2. **添加** 验证逻辑
3. **逐步增加** 更多格式支持
