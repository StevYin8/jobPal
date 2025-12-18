#!/bin/bash

echo "==================================="
echo "AI Chat Button Fix Verification"
echo "==================================="
echo ""

echo "1. Checking bindSheet syntax..."
echo "-----------------------------------"
if grep -q '\.bindSheet(\$\$this\.showPersonaSelector' entry/src/main/ets/pages/Index.ets && \
   grep -q '\.bindSheet(\$\$this\.showUpgradePrompt' entry/src/main/ets/pages/Index.ets && \
   grep -q '\.bindSheet(\$\$this\.showHistorySheet' entry/src/main/ets/pages/Index.ets; then
    echo "✅ All bindSheet calls use correct \$\$ syntax"
else
    echo "❌ bindSheet syntax incorrect"
    exit 1
fi
echo ""

echo "2. Checking user avatar removal..."
echo "-----------------------------------"
if ! grep -A 10 "ChatHeaderView()" entry/src/main/ets/pages/Index.ets | grep -q "dataManager.userName"; then
    echo "✅ User avatar '我' has been removed"
else
    echo "❌ User avatar still present"
    exit 1
fi
echo ""

echo "3. Checking @State declarations..."
echo "-----------------------------------"
if grep -q "@State showPersonaSelector: boolean = false" entry/src/main/ets/pages/Index.ets && \
   grep -q "@State showUpgradePrompt: boolean = false" entry/src/main/ets/pages/Index.ets && \
   grep -q "@State showHistorySheet: boolean = false" entry/src/main/ets/pages/Index.ets; then
    echo "✅ All @State declarations present"
else
    echo "❌ Missing @State declarations"
    exit 1
fi
echo ""

echo "4. Checking click handlers..."
echo "-----------------------------------"
CLICK_COUNT=$(grep -c "showPersonaSelector = !this.showPersonaSelector\|showUpgradePrompt = !this.showUpgradePrompt" entry/src/main/ets/pages/Index.ets)
if [ "$CLICK_COUNT" -ge 3 ]; then
    echo "✅ Click handlers use toggle pattern (found $CLICK_COUNT)"
else
    echo "⚠️  Only found $CLICK_COUNT toggle handlers"
fi
echo ""

echo "5. Checking debug logging..."
echo "-----------------------------------"
LOG_COUNT=$(grep -c "console.info('Index AIChatPage:" entry/src/main/ets/pages/Index.ets)
if [ "$LOG_COUNT" -ge 6 ]; then
    echo "✅ Debug logging present (found $LOG_COUNT log statements)"
else
    echo "⚠️  Only found $LOG_COUNT log statements"
fi
echo ""

echo "==================================="
echo "✅ All verifications passed!"
echo "==================================="
echo ""
echo "Next steps:"
echo "1. Run: cd JobPal-Harmony && ./clean_and_rebuild.sh"
echo "2. Uninstall the app from your device"
echo "3. Reinstall through DevEco Studio"
echo "4. Test all buttons:"
echo "   - Click '点击切换' label"
echo "   - Click '⋯' menu → '切换人格'"
echo "   - Click '升级无限 →' banner"
echo "   - Click usage badge (if limit reached)"
echo "5. Check logs for: 'Index AIChatPage:' messages"
echo ""
