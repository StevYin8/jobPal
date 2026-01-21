#!/bin/bash

echo "=================================================="
echo "电鸭爬虫设置向导"
echo "=================================================="
echo ""

# 检查 Python 环境
if [ ! -f "/Users/stev/PyCharmMiscProject/.venv/bin/python" ]; then
    echo "❌ 虚拟环境未找到"
    echo "   请先激活虚拟环境"
    exit 1
fi

PYTHON="/Users/stev/PyCharmMiscProject/.venv/bin/python"

echo "✅ Python 环境: OK"
echo ""

# 检查 Playwright
echo "检查 Playwright..."
if ! $PYTHON -c "import playwright" 2>/dev/null; then
    echo "❌ Playwright 未安装"
    echo "   正在安装..."
    pip install playwright
    playwright install chromium
fi

echo "✅ Playwright: OK"
echo ""

# 显示选项
echo "请选择操作:"
echo ""
echo "1. 测试运行（不保存，快速验证）"
echo "2. 正式运行（保存到数据库，获取 3 个月数据）"
echo "3. 自定义运行"
echo "4. 查看帮助"
echo "5. 退出"
echo ""

read -p "请选择 [1-5]: " choice

case $choice in
    1)
        echo ""
        echo "🧪 测试模式"
        echo "   滚动 5 次，不保存到数据库"
        echo ""
        $PYTHON scripts/scrape_eleduck_init.py --test --scrolls 5
        ;;
    2)
        echo ""
        echo "⚠️  正式模式"
        echo "   将滚动 100 次，获取约 3 个月数据"
        echo "   预计时间: 8-10 分钟"
        echo "   预计结果: ~1200 个招聘职位"
        echo ""
        read -p "确认继续? [y/N]: " confirm
        if [ "$confirm" = "y" ] || [ "$confirm" = "Y" ]; then
            $PYTHON scripts/scrape_eleduck_init.py --save --scrolls 100
        else
            echo "已取消"
        fi
        ;;
    3)
        echo ""
        read -p "请输入滚动次数 [默认 100]: " scrolls
        scrolls=${scrolls:-100}
        
        echo ""
        echo "模式选择:"
        echo "1. 测试模式（不保存）"
        echo "2. 正式模式（保存）"
        read -p "请选择 [1-2]: " mode
        
        if [ "$mode" = "1" ]; then
            $PYTHON scripts/scrape_eleduck_init.py --test --scrolls $scrolls
        else
            $PYTHON scripts/scrape_eleduck_init.py --save --scrolls $scrolls
        fi
        ;;
    4)
        echo ""
        cat << 'EOF'
电鸭爬虫使用说明
================

1. 首次初始化
   - 使用 Playwright 滚动加载获取历史数据
   - 推荐滚动 100 次（约 3 个月数据）
   - 预计时间: 8-10 分钟

2. 日常运行
   - 系统自动在每天凌晨 1 点运行
   - 使用 Feed API 抓取增量数据
   - 无需手动操作

3. 数据量
   - 100 次滚动: ~3000 条帖子, ~1200 个招聘
   - 每天新增: 2-5 个招聘职位

4. 验证
   - 查看状态: curl http://localhost:8000/api/jobs/scheduler/status
   - 查看日志: tail -f logs/app.log | grep eleduck

详细文档: ELEDUCK_SETUP_GUIDE.md
EOF
        ;;
    5)
        echo "再见！"
        exit 0
        ;;
    *)
        echo "无效选择"
        exit 1
        ;;
esac

echo ""
echo "=================================================="
echo "✅ 完成！"
echo "=================================================="
echo ""
echo "下一步:"
echo "1. 启动后端服务: uvicorn app.main:app --reload"
echo "2. 查看定时任务: curl http://localhost:8000/api/jobs/scheduler/status"
echo "3. 系统将在每天凌晨 1 点自动抓取增量数据"
echo ""
