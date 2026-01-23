#!/usr/bin/env python3
"""
通过浏览器开发者工具手动找到 API 的指南
"""

print("""
=== 阿里巴巴招聘 API 查找指南 ===

由于 Playwright 在你的系统上崩溃，我们用手动方式找 API：

步骤 1: 打开浏览器
-----------------
在 Chrome/Safari 中访问：
https://careers.aliyun.com/campus/position-list

步骤 2: 打开开发者工具
---------------------
按 F12 或 Cmd+Option+I

步骤 3: 切换到 Network 标签
--------------------------
1. 点击 "Network" 标签
2. 勾选 "Preserve log"（保留日志）
3. 在过滤器中输入：XHR 或 Fetch

步骤 4: 刷新页面
---------------
按 Cmd+R 刷新页面，观察 Network 请求

步骤 5: 找到职位数据 API
-----------------------
查找包含以下关键词的请求：
- position
- job
- list
- recruit
- api
- data

点击这些请求，查看：
- Request URL（请求地址）
- Request Method（GET/POST）
- Query String Parameters（查询参数）
- Response（响应数据）

步骤 6: 验证 API
---------------
找到返回职位列表的 API 后，记录：
1. 完整 URL
2. 请求方法
3. 必需参数
4. 响应格式

示例：
URL: https://careers.aliyun.com/api/v1/positions
Method: GET
Params: page=1, type=campus, lang=zh
Response: {"data": {"list": [...]}}

步骤 7: 测试 API
---------------
用 curl 测试：
curl 'https://careers.aliyun.com/api/v1/positions?page=1&type=campus' \\
  -H 'User-Agent: Mozilla/5.0...'

步骤 8: 告诉我结果
-----------------
把找到的 API 信息告诉我：
- API URL
- 参数
- 响应示例（前 500 字符）

我会帮你更新配置文件。

=== 快速提示 ===

如果页面上显示 50+ 个职位，那么：
1. 这些数据一定是通过 API 加载的
2. 在 Network 标签中一定能找到对应的请求
3. 通常是 JSON 格式的响应
4. URL 可能包含 /api/, /data/, /list/ 等路径

找到后直接告诉我 API URL 和参数即可！
""")
