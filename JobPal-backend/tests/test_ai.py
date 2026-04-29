#!/usr/bin/env python3
"""
Test streaming output with DashScope compatible-mode API.

运行: python3 -m tests.test_ai
"""
import sys
import os
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from app.config import get_settings
from app.services.qwen_compatible_client import QwenCompatibleClient

settings = get_settings()

def test_streaming():
    """Test streaming AI call."""
    print("Testing streaming output...")
    print("-" * 50)

    client = QwenCompatibleClient(settings.dashscope_api_key)
    responses = client.stream_chat(
        model=settings.ai_chat_model,
        messages=[
            {"role": "system", "content": "你是一个求职app的助手。"},
            {"role": "user", "content": "你好，我是一个软件工程师，3年工作经验，请帮我推荐北京的年薪50万、WLB好的工作"}
        ],
        temperature=0.7,
        enable_thinking=False,
    )
    
    # 逐块接收并打印
    print("回复: ", end="", flush=True)
    full_content = ""
    usage = None
    
    for chunk in responses:
        if chunk.get("error"):
            error = chunk["error"]
            print(f"\n错误: {error.get('code')} - {error.get('message')}")
            break
        content = chunk.get("content") or ""
        if content:
            print(content, end="", flush=True)
            full_content += content
        if chunk.get("usage"):
            usage = chunk["usage"]
    
    print("\n" + "-" * 50)
    if usage:
        print(f"输入 tokens: {usage['input_tokens']}")
        print(f"输出 tokens: {usage['output_tokens']}")

if __name__ == "__main__":
    test_streaming()
