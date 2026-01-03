#!/usr/bin/env python3
"""
OpenObserve 请求追踪工具

根据 request_id 或 trace_id 查询一次请求的所有日志。

使用方法:
    python scripts/trace_request.py <request_id_or_trace_id>
    python scripts/trace_request.py --trace <trace_id>
    python scripts/trace_request.py --request <request_id>
    python scripts/trace_request.py --user <user_id> --last 1h

环境变量:
    OPENOBSERVE_URL: OpenObserve API地址 (默认: http://localhost:5080)
    OPENOBSERVE_ORG: 组织名 (默认: default)
    OPENOBSERVE_STREAM: 日志流名 (默认: jobpal)
    OPENOBSERVE_USER: 用户名
    OPENOBSERVE_PASSWORD: 密码
"""
import argparse
import json
import os
import sys
from datetime import datetime, timedelta
from typing import Optional

try:
    import requests
except ImportError:
    print("请安装 requests: pip install requests")
    sys.exit(1)


def parse_duration(duration_str: str) -> timedelta:
    """解析时间范围字符串，如 '1h', '30m', '7d'"""
    unit = duration_str[-1].lower()
    value = int(duration_str[:-1])
    
    if unit == 'm':
        return timedelta(minutes=value)
    elif unit == 'h':
        return timedelta(hours=value)
    elif unit == 'd':
        return timedelta(days=value)
    else:
        raise ValueError(f"不支持的时间单位: {unit}，支持 m/h/d")


def query_openobserve(
    url: str,
    org: str,
    stream: str,
    username: str,
    password: str,
    query: str,
    start_time: datetime,
    end_time: datetime,
) -> list:
    """查询 OpenObserve"""
    
    api_url = f"{url}/api/{org}/_search"
    
    payload = {
        "query": {
            "sql": query,
            "start_time": int(start_time.timestamp() * 1000000),
            "end_time": int(end_time.timestamp() * 1000000),
            "from": 0,
            "size": 1000,
        }
    }
    
    try:
        response = requests.post(
            api_url,
            auth=(username, password),
            json=payload,
            timeout=30,
            headers={"Content-Type": "application/json"}
        )
        
        if response.status_code != 200:
            print(f"查询失败: {response.status_code} - {response.text}")
            return []
        
        data = response.json()
        return data.get("hits", [])
        
    except Exception as e:
        print(f"请求失败: {e}")
        return []


def format_log_entry(entry: dict) -> str:
    """格式化日志条目"""
    timestamp = entry.get("_timestamp", 0)
    if timestamp:
        dt = datetime.fromtimestamp(timestamp / 1000000)
        time_str = dt.strftime("%Y-%m-%d %H:%M:%S.%f")[:-3]
    else:
        time_str = "---"
    
    level = entry.get("level", "INFO")
    request_id = entry.get("request_id", "-")
    message = entry.get("message", "")
    module = entry.get("module", "")
    function = entry.get("function", "")
    line = entry.get("line", "")
    
    # 颜色代码
    colors = {
        "DEBUG": "\033[36m",    # Cyan
        "INFO": "\033[32m",     # Green
        "WARNING": "\033[33m",  # Yellow
        "ERROR": "\033[31m",    # Red
        "CRITICAL": "\033[35m", # Magenta
    }
    reset = "\033[0m"
    color = colors.get(level, "")
    
    return (
        f"{time_str} | {color}{level:8}{reset} | {request_id} | "
        f"{module}:{function}:{line} - {message}"
    )


def main():
    parser = argparse.ArgumentParser(
        description="OpenObserve 请求追踪工具",
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog=__doc__
    )
    
    parser.add_argument(
        "id",
        nargs="?",
        help="request_id 或 trace_id"
    )
    parser.add_argument(
        "--trace", "-t",
        help="按 trace_id 查询"
    )
    parser.add_argument(
        "--request", "-r",
        help="按 request_id 查询"
    )
    parser.add_argument(
        "--user", "-u",
        help="按 user_id 查询"
    )
    parser.add_argument(
        "--endpoint", "-e",
        help="按 endpoint 查询"
    )
    parser.add_argument(
        "--last", "-l",
        default="1h",
        help="查询最近多长时间的日志 (默认: 1h)"
    )
    parser.add_argument(
        "--json", "-j",
        action="store_true",
        help="输出原始 JSON"
    )
    parser.add_argument(
        "--url",
        default=os.environ.get("OPENOBSERVE_URL", "http://localhost:5080"),
        help="OpenObserve URL"
    )
    parser.add_argument(
        "--org",
        default=os.environ.get("OPENOBSERVE_ORG", "default"),
        help="OpenObserve 组织"
    )
    parser.add_argument(
        "--stream",
        default=os.environ.get("OPENOBSERVE_STREAM", "jobpal"),
        help="日志流名称"
    )
    
    args = parser.parse_args()
    
    # 获取认证信息
    username = os.environ.get("OPENOBSERVE_USER", "admin@jobpal.com")
    password = os.environ.get("OPENOBSERVE_PASSWORD", "")
    
    if not password:
        print("错误: 请设置 OPENOBSERVE_PASSWORD 环境变量")
        sys.exit(1)
    
    # 构建查询条件
    conditions = []
    
    if args.trace:
        conditions.append(f"trace_id = '{args.trace}'")
    elif args.request:
        conditions.append(f"request_id = '{args.request}'")
    elif args.user:
        conditions.append(f"user_id = '{args.user}'")
    elif args.endpoint:
        conditions.append(f"endpoint LIKE '%{args.endpoint}%'")
    elif args.id:
        # 自动判断是 request_id (短) 还是 trace_id (UUID)
        if len(args.id) == 8:
            conditions.append(f"request_id = '{args.id}'")
        else:
            conditions.append(f"trace_id = '{args.id}'")
    else:
        # 无条件则查询最近的日志
        pass
    
    # 构建 SQL
    where_clause = " AND ".join(conditions) if conditions else "1=1"
    query = f"SELECT * FROM \"{args.stream}\" WHERE {where_clause} ORDER BY _timestamp ASC"
    
    # 计算时间范围
    end_time = datetime.now()
    start_time = end_time - parse_duration(args.last)
    
    print(f"🔍 查询: {query}")
    print(f"⏰ 时间范围: {start_time} ~ {end_time}")
    print("-" * 80)
    
    # 执行查询
    results = query_openobserve(
        url=args.url,
        org=args.org,
        stream=args.stream,
        username=username,
        password=password,
        query=query,
        start_time=start_time,
        end_time=end_time,
    )
    
    if not results:
        print("未找到匹配的日志")
        return
    
    print(f"找到 {len(results)} 条日志\n")
    
    if args.json:
        print(json.dumps(results, indent=2, ensure_ascii=False))
    else:
        for entry in results:
            print(format_log_entry(entry))
    
    # 统计信息
    print("\n" + "-" * 80)
    print(f"📊 统计:")
    
    # 按 level 统计
    levels = {}
    for entry in results:
        level = entry.get("level", "UNKNOWN")
        levels[level] = levels.get(level, 0) + 1
    
    for level, count in sorted(levels.items()):
        print(f"   {level}: {count}")
    
    # 唯一的 trace_id
    trace_ids = set(entry.get("trace_id", "-") for entry in results if entry.get("trace_id") != "-")
    if trace_ids:
        print(f"\n🔗 相关的 trace_id:")
        for tid in trace_ids:
            print(f"   {tid}")


if __name__ == "__main__":
    main()
