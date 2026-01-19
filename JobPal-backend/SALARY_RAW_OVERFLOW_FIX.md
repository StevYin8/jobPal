# Salary Raw Field Overflow Fix

## Problem
`Data too long for column 'salary_raw' at row 1` error when running test option 14.

**Additional Error**: `local variable 're' referenced before assignment` when running scraper.

## Root Cause

### Issue 1: Field Overflow
The database field `salary_raw` is defined as `VARCHAR(100)`, but the code was trying to store up to 200 characters:

**Location 1**: `tests/test_scraper.py` line 1134
```python
job.salary_raw = job.description[:200] if salary_min else None  # ❌ 200 chars
```

**Location 2**: `app/services/scraper/sources/v2ex.py` line 1242
```python
salary_raw=pos_desc[:200] if salary_min else detail.salary_raw  # ❌ 200 chars
```

### Issue 2: Missing Import
The `re` module was not imported at the top of `tests/test_scraper.py`, causing runtime errors when the regex code was executed.

## Solution

### Fix 1: Extract Actual Salary Text
Changed the logic to:
1. **Extract actual salary text** from description using regex pattern
2. **Limit to 100 characters** to match database field size
3. **Fallback to formatted salary** if no match found (e.g., "30k-50k·15薪")

### Fix 2: Add Missing Import
Added `import re` at the top of `tests/test_scraper.py` and removed inline imports.

### Fixed Code (tests/test_scraper.py)
```python
# At top of file
import re

# In the salary update section (no inline import)
# 尝试从 description 中提取薪资文本（限制100字符以内）
salary_pattern = r'(\d+[kKwW万千]?\s*[-~至]\s*\d+[kKwW万千]?(?:\s*[·•\*x×]\s*\d+(?:\s*薪)?)?)'
match = re.search(salary_pattern, job.description or '')
if match:
    job.salary_raw = match.group(1)[:100]  # ✅ Extract actual salary, max 100 chars
else:
    # 如果没找到，使用格式化的薪资范围
    job.salary_raw = f"{salary_min//1000}k-{salary_max//1000}k"
    if salary_months and salary_months != 12:
        job.salary_raw += f"·{salary_months}薪"
```

### Fixed Code (v2ex.py)
```python
# re module already imported at top of file

# 提取薪资原文（限制100字符）
salary_raw_text = None
if salary_min:
    salary_pattern = r'(\d+[kKwW万千]?\s*[-~至]\s*\d+[kKwW万千]?(?:\s*[·•\*x×]\s*\d+(?:\s*薪)?)?)'
    match = re.search(salary_pattern, pos_desc)
    if match:
        salary_raw_text = match.group(1)[:100]  # ✅ Extract actual salary, max 100 chars
    else:
        salary_raw_text = f"{salary_min//1000}k-{salary_max//1000}k"
        if salary_months and salary_months != 12:
            salary_raw_text += f"·{salary_months}薪"
else:
    salary_raw_text = detail.salary_raw
```

## Benefits
1. **No more overflow errors** - Always respects 100 char limit
2. **Better data quality** - Stores actual salary text, not random description text
3. **Consistent format** - Falls back to clean format like "30k-50k·15薪"
4. **No import errors** - `re` module properly imported at file level

## Testing
Run test option 14 to verify the fix:
```bash
cd JobPal-backend
python3 -m tests.test_scraper
# Select option 14
```

Or run the scraper directly:
```bash
cd JobPal-backend
python3 -m tests.test_scraper
# Select option 11 (3 months scrape)
```

## Related Issues
- Task 1: SSL connection errors (fixed) ✅
- Task 2: salary_months parsing (fixed) ✅
- Task 3: company_address extraction (fixed) ✅
- Task 4: salary_raw overflow (fixed) ✅
- Task 5: re module import error (fixed) ✅

## Files Modified
- `JobPal-backend/tests/test_scraper.py` (added `import re` at top, line 1134-1145 fixed)
- `JobPal-backend/app/services/scraper/sources/v2ex.py` (line 1232-1242 fixed, removed inline import)
