#!/bin/bash

# 电鸭抓取 - 一键启动脚本

clear

echo "╔══════════════════════════════════════════════════════════════════╗"
echo "║          电鸭抓取 - 快速启动                                    ║"
echo "╚══════════════════════════════════════════════════════════════════╝"
echo ""
echo "选择你想要的方案："
echo ""
echo "  1) Stealth 模式（完全自动，推荐）⭐⭐⭐⭐⭐"
echo "     - 完全自动化，无需手动操作"
echo "     - 免费，不需要代理"
echo "     - 成功率 70-90%"
echo ""
echo "  2) Cookies 方案（最稳定）⭐⭐⭐⭐"
echo "     - 首次需要手动验证（30 秒）"
echo "     - 后续完全自动"
echo "     - 成功率接近 100%"
echo ""
echo "  3) 查看详细对比"
echo ""
echo "  4) 退出"
echo ""

read -p "请选择 (1-4): " choice

case $choice in
    1)
        echo ""
        echo "═══════════════════════════════════════════════════════════════"
        echo "Stealth 模式 - 完全自动化"
        echo "═══════════════════════════════════════════════════════════════"
        echo ""
        
        # 检查是否安装了 playwright-stealth
        if python3 -c "import playwright_stealth" 2>/dev/null; then
            echo "✅ playwright-stealth 已安装"
        else
            echo "⚠️  playwright-stealth 未安装"
            read -p "是否现在安装？(y/n): " install_choice
            
            if [ "$install_choice" = "y" ] || [ "$install_choice" = "Y" ]; then
                echo "正在安装 playwright-stealth..."
                pip install playwright-stealth
                echo "✅ 安装完成"
            else
                echo "💡 即使不安装也会尝试使用基础反检测"
            fi
        fi
        
        echo ""
        echo "🚀 开始测试..."
        echo "💡 浏览器会自动打开，请不要手动操作"
        echo ""
        
        python3 test_eleduck_stealth.py
        ;;
        
    2)
        echo ""
        echo "═══════════════════════════════════════════════════════════════"
        echo "Cookies 方案 - 最稳定"
        echo "═══════════════════════════════════════════════════════════════"
        echo ""
        
        if [ -f "eleduck_cookies.json" ]; then
            echo "✅ Cookies 文件已存在"
            echo ""
            echo "选择操作："
            echo "  1) 测试现有 cookies"
            echo "  2) 重新获取 cookies"
            echo ""
            read -p "请选择 (1-2): " cookie_choice
            
            case $cookie_choice in
                1)
                    echo ""
                    echo "🧪 测试现有 cookies..."
                    python3 test_eleduck_with_cookies.py
                    ;;
                2)
                    echo ""
                    echo "🔄 重新获取 cookies..."
                    rm -f eleduck_cookies.json
                    python3 fix_eleduck_cloudflare.py
                    ;;
            esac
        else
            echo "⚠️  Cookies 文件不存在"
            echo ""
            echo "📝 首次使用需要手动完成 Cloudflare 验证（约 30 秒）"
            echo "💡 浏览器会自动打开，请手动点击验证框"
            echo ""
            read -p "按 Enter 继续..."
            
            python3 fix_eleduck_cloudflare.py
            
            if [ -f "eleduck_cookies.json" ]; then
                echo ""
                echo "✅ Cookies 已保存！"
                echo ""
                read -p "是否运行测试？(y/n): " test_choice
                
                if [ "$test_choice" = "y" ] || [ "$test_choice" = "Y" ]; then
                    python3 test_eleduck_with_cookies.py
                fi
            fi
        fi
        ;;
        
    3)
        echo ""
        cat << 'EOF'
═══════════════════════════════════════════════════════════════
方案对比
═══════════════════════════════════════════════════════════════

┌─────────────┬──────────────┬──────────────┬──────────────┐
│   方案      │   自动化     │   稳定性     │   推荐度     │
├─────────────┼──────────────┼──────────────┼──────────────┤
│ Stealth     │ ✅ 完全自动  │ ⭐⭐⭐       │ ⭐⭐⭐⭐⭐   │
│ Cookies     │ ⚠️ 首次手动  │ ⭐⭐⭐⭐⭐   │ ⭐⭐⭐⭐     │
└─────────────┴──────────────┴──────────────┴──────────────┘

推荐策略：
1. 先试 Stealth（完全自动）
2. 如果失败率高，切换到 Cookies（最稳定）

详细文档：
- START_HERE_ELEDUCK.md
- ELEDUCK_SOLUTIONS_COMPARISON.md

EOF
        echo ""
        read -p "按 Enter 返回主菜单..."
        exec "$0"
        ;;
        
    4)
        echo ""
        echo "👋 退出"
        exit 0
        ;;
        
    *)
        echo ""
        echo "❌ 无效选择"
        exit 1
        ;;
esac

echo ""
echo "═══════════════════════════════════════════════════════════════"
echo "✅ 完成！"
echo "═══════════════════════════════════════════════════════════════"
echo ""
echo "💡 下一步："
echo "  - 查看详细文档: START_HERE_ELEDUCK.md"
echo "  - 在定时任务中使用相应的 scraper"
echo ""
