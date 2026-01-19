# Multi-Position Number Format Detection Fix

## Problem
职位 ID 461 包含 3 个独立岗位，但没有被拆分：

**原标题**: `资深研发负责人 / Tech Lead / 全栈 / 偏后端工程师 / iOS / Android 工程师`

**描述中的岗位**:
```
1. 资深研发经理
   岗位职责...
   任职要求...

2. 全栈/服务端
   岗位职责...
   任职要求...

3. 客户端（iOS/Android）
   岗位职责...
   任职要求...
```

## Root Cause
多岗位检测器的 `POSITION_TITLE_PATTERNS` 没有包含**数字编号格式**的岗位标题模式。

现有模式只匹配：
- `【岗位名】`
- `[岗位名]`
- `岗位一：xxx`
- `### 岗位名`

但**不匹配**：
- `1. 岗位名`
- `2. 岗位名`
- `3. 岗位名`

## Solution
在 `POSITION_TITLE_PATTERNS` 中添加数字编号格式的正则表达式：

```python
# 数字编号 + 岗位名格式：1. 后端工程师、2. iOS工程师（新增）
re.compile(r'^[1-9]\.\s+(.+?(?:工程师|开发|设计师|经理|总监|专员|主管|架构师|实习生|运营|测试|算法|产品|负责人|Lead|lead).*?)$', re.MULTILINE),
```

同时扩展 `POSITION_KEYWORDS` 以包含更多岗位关键词：
- `负责人`
- `全栈`
- `服务端`
- `客户端`
- `iOS`
- `Android`
- `Tech Lead`

## Testing
创建了测试脚本 `test_multi_position_number_format.py` 来验证修复。

测试用例：
```python
test_description = """
1. 资深研发经理
岗位职责...

2. 全栈/服务端
岗位职责...

3. 客户端（iOS/Android）
岗位职责...
"""
```

预期结果：
- ✅ 检测为多岗位
- ✅ 找到 3 个岗位标题
- ✅ 拆分为 3 个独立职位
- ✅ 创建 3 个 JobItem

## How to Re-process Existing Data
要重新处理数据库中已有的职位（如 ID 461），运行：

```bash
cd JobPal-backend
python3 -m tests.test_scraper
# 选择选项 14: 修复现有数据
```

或者使用 SQL 直接查询需要重新处理的职位：

```sql
SELECT id, title, source_id 
FROM jobs 
WHERE title LIKE '%/%/%' 
  AND source_id NOT LIKE '%_pos%'
  AND description LIKE '%1. %'
  AND description LIKE '%2. %';
```

## Files Modified
- `JobPal-backend/app/services/multi_position_detector.py`
  - 添加数字编号格式的正则模式
  - 扩展岗位关键词列表

## Related Issues
- 多岗位检测逻辑改进
- 支持更多岗位标题格式
- 提高拆分准确率

## Examples of Supported Formats
修复后支持的岗位标题格式：

1. **数字编号** (新增)
   ```
   1. 后端工程师
   2. iOS 工程师
   3. Android 工程师
   ```

2. **中文括号**
   ```
   【后端工程师】
   【iOS 工程师】
   ```

3. **英文括号**
   ```
   [后端工程师]
   [iOS 工程师]
   ```

4. **岗位序号**
   ```
   岗位一：后端工程师
   岗位二：iOS 工程师
   ```

5. **Markdown 标题**
   ```
   ### 后端工程师
   ### iOS 工程师
   ```

6. **分隔符格式**
   ```
   -----------------------------------
   后端工程师
   岗位职责...
   -----------------------------------
   iOS 工程师
   岗位职责...
   ```
