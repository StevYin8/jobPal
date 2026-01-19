# 快速测试命令

## 🚀 快速开始

```bash
cd JobPal-backend

# 方法 1: 交互式菜单
python3 -m tests.test_scraper
# 然后选择 16

# 方法 2: 直接运行（推荐）
python3 -m tests.test_scraper 16
# 输入: 2 (测试 2 页)

# 方法 3: 使用别名
python3 -m tests.test_scraper test
python3 -m tests.test_scraper comprehensive
```

## 📋 所有测试选项

```bash
# 基础测试（快速，不落库）
python3 -m tests.test_scraper 1    # 列表解析
python3 -m tests.test_scraper 2    # 单个详情
python3 -m tests.test_scraper 5    # 薪资解析
python3 -m tests.test_scraper 6    # 技能提取

# 完整测试（不落库）
python3 -m tests.test_scraper 7    # 完整爬取预览
python3 -m tests.test_scraper 16   # 完整测试流程 ✨

# JD 解析测试
python3 -m tests.test_scraper 9    # 示例文本
python3 -m tests.test_scraper 10   # 真实职位

# 数据库操作（⚠️ 会写入）
python3 -m tests.test_scraper 3    # 保存 1 条测试
python3 -m tests.test_scraper 8    # 完整爬取并保存
python3 -m tests.test_scraper 12   # 爬取 3 个月数据
python3 -m tests.test_scraper 14   # 重新解析数据
```

## 🧪 推荐测试流程

### 第一次测试
```bash
# 1. 快速验证基本功能
python3 test_pipeline_simple.py

# 2. 完整测试（2 页，不落库）
echo "2" | python3 -m tests.test_scraper 16

# 3. 如果测试通过，保存 1 条数据验证
echo "y" | python3 -m tests.test_scraper 3

# 4. 确认无误后，完整爬取
python3 -m tests.test_scraper 8
```

### 日常测试
```bash
# 测试新功能
python3 -m tests.test_scraper 16

# 查看数据库
python3 -m tests.test_scraper 4
```

### 问题排查
```bash
# 测试标题解析
python3 -m tests.test_scraper 1

# 测试 JD 解析
python3 -m tests.test_scraper 9

# 测试多岗位拆分
python3 -m tests.test_scraper 16
# 查看输出中的"拆分阶段"

# 修复错误拆分
python3 -m tests.test_scraper 15
```

## 📊 查看测试结果

测试输出会显示：
- ✅ 成功的操作
- ❌ 失败的操作
- ⚠️  警告信息
- 📊 统计数据
- 💡 改进建议

## 🔧 常用调试命令

```bash
# 查看数据库中的职位
python3 -m tests.test_scraper 4

# 测试薪资解析
python3 -m tests.test_scraper 5

# 测试技能提取
python3 -m tests.test_scraper 6

# 批量解析 JD
python3 -m tests.test_scraper 11
```

## ⚡ 性能测试

```bash
# 测试 1 页（约 20 个职位）
echo "1" | python3 -m tests.test_scraper 16

# 测试 2 页（约 40 个职位）
echo "2" | python3 -m tests.test_scraper 16

# 测试 5 页（约 100 个职位）
echo "5" | python3 -m tests.test_scraper 16
```

## 🎯 测试目标

运行测试 16 后，期望看到：

```
【爬取阶段】
  页数: 2/2                    ✅ 应该等于输入的页数
  列表项: 40                   ✅ 每页约 20 个
  非招聘过滤: 5                ✅ 正常范围

【详情阶段】
  详情获取成功: 5              ✅ 应该 > 0
  详情获取失败: 0              ✅ 应该 = 0 或很小

【拆分阶段】
  多岗位检测: 1                ✅ 可能有，也可能没有
  拆分后职位数: 7              ✅ >= 详情获取成功数

【解析阶段】
  JD 解析成功: 6               ✅ 成功率 > 80%
  JD 解析失败: 1               ✅ 失败率 < 20%
  联系方式提取: 4              ✅ 约 50-70%
  学历提取: 5                  ✅ 约 70-90%

【数据质量】
  完整职位: 6                  ✅ 完整率 > 80%
  有问题职位: 1                ✅ 问题率 < 20%
```

## 🚨 常见错误

### 错误 1: 详情获取失败
```
【详情阶段】
  详情获取成功: 0
  详情获取失败: 5
```
**原因：** 网络问题或反爬
**解决：** 检查网络，增加请求间隔

### 错误 2: JD 解析失败率高
```
【解析阶段】
  JD 解析成功: 1
  JD 解析失败: 6
```
**原因：** AI 服务问题
**解决：** 检查 `.env` 中的 API key

### 错误 3: 数据完整率低
```
【数据质量】
  完整职位: 2
  有问题职位: 5
```
**原因：** 解析逻辑问题
**解决：** 查看问题列表，针对性修复

## 📝 测试日志

测试会输出详细日志，包括：
- 每个阶段的进度
- 每个职位的处理结果
- 发现的问题和警告
- 最终的统计数据
- 改进建议

## 💾 不落库测试

以下测试**不会**写入数据库：
- ✅ 测试 1, 2, 5, 6, 7, 9, 16

以下测试**会**写入数据库：
- ⚠️  测试 3, 8, 11, 12, 13, 14

## 🎓 学习资源

- `COMPREHENSIVE_TEST_GUIDE.md` - 详细测试指南
- `TEST_SUMMARY.md` - 测试总结
- `tests/test_scraper.py` - 测试代码

## 🤝 贡献

发现问题？
1. 运行测试 16
2. 查看输出的问题列表
3. 根据建议修复
4. 再次运行测试验证

## 📞 需要帮助？

查看测试输出中的：
- 💡 建议部分
- 问题列表
- 统计数据

或查看：
- `COMPREHENSIVE_TEST_GUIDE.md` - 常见问题解答
- `TEST_SUMMARY.md` - 如何修复问题
