# 电鸭爬虫测试指南

## 🎯 测试目的

在正式运行初始化脚本前，先测试 Playwright 爬虫是否正常工作。

## 🚀 快速测试

### 方法 1：一键测试（推荐）

```bash
./test_eleduck_quick.sh
```

选择选项 1（快速测试），约 15 秒完成。

### 方法 2：命令行测试

```bash
# 快速测试（3次滚动，约15秒）
python tests/scraper/test_eleduck_playwright.py --scrolls 3

# 标准测试（5次滚动，约25秒）
python tests/scraper/test_eleduck_playwright.py --scrolls 5
```

## 📋 测试内容

测试套件包含 5 个测试：

1. **基础抓取测试** - 验证 Playwright 能否正常工作
2. **数据质量测试** - 验证数据完整性和有效性
3. **数据预览测试** - 显示抓取的数据样本
4. **性能测试** - 验证抓取速度和效率
5. **数据库测试** - 验证保存和去重功能

## ✅ 预期结果

成功的测试输出应该包含：

```
✅ 抓取完成！
   找到: 100+ 个职位
   耗时: 20-30 秒

✅ 数据质量测试通过！
✅ 所有测试通过！
```

## 📊 测试数据

| 滚动次数 | 时间 | 数据量 | 用途 |
|---------|------|--------|------|
| 3 | 15秒 | ~90条 | 快速验证 |
| 5 | 25秒 | ~150条 | 标准测试 |
| 10 | 50秒 | ~300条 | 完整测试 |

## 🔧 单项测试

如果需要单独测试某个功能：

```bash
# 只测试基础抓取
python tests/scraper/test_eleduck_playwright.py --test basic --scrolls 3

# 只测试数据质量
python tests/scraper/test_eleduck_playwright.py --test quality --scrolls 5

# 只测试数据预览
python tests/scraper/test_eleduck_playwright.py --test preview --scrolls 5

# 只测试数据库保存
python tests/scraper/test_eleduck_playwright.py --test database --scrolls 5
```

## ⚠️ 故障排查

### 问题 1：浏览器启动失败

```bash
playwright install chromium
```

### 问题 2：测试超时

正常现象，Playwright 需要时间启动浏览器。

### 问题 3：数据量为 0

检查网络连接，或稍后重试。

## 🎯 测试流程

推荐的测试流程：

```bash
# 1. 快速测试（验证基本功能）
python tests/scraper/test_eleduck_playwright.py --scrolls 3

# 2. 如果通过，运行标准测试
python tests/scraper/test_eleduck_playwright.py --scrolls 5

# 3. 如果通过，运行数据库测试
python tests/scraper/test_eleduck_playwright.py --test database --scrolls 5

# 4. 全部通过后，运行正式初始化
python scripts/scrape_eleduck_init.py --save --scrolls 100
```

## 📝 测试报告

测试完成后，会显示详细报告：

- ✅ 通过的测试数量
- ❌ 失败的测试数量
- 📊 数据统计信息
- ⚡ 性能指标

## 🎉 下一步

测试全部通过后，可以运行正式的初始化脚本：

```bash
# 正式运行（获取3个月数据）
python scripts/scrape_eleduck_init.py --save --scrolls 100
```

或使用一键设置：

```bash
./setup_eleduck.sh
```

## 📚 相关文档

- [测试详细说明](tests/scraper/README_ELEDUCK_TEST.md)
- [完整解决方案](ELEDUCK_COMPLETE_SOLUTION.md)
- [设置指南](ELEDUCK_SETUP_GUIDE.md)
