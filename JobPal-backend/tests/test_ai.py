#!/usr/bin/env python3
"""
Test streaming output with DashScope API.

运行: python3 -m tests.test_ai
"""
import sys
import os
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

import dashscope
from dashscope import Generation

dashscope.api_key = "sk-9fb7e991014d432f880057fcb5a6c442"

def test_streaming():
    """Test streaming AI call."""
    print("Testing streaming output...")
    print("-" * 50)
    
    responses = Generation.call(
        model="qwen3.6-plus",
        messages=[
            {"role": "system", "content": "你是一个求职app的助手。"},
            {"role": "user", "content": "你好，我是一个软件工程师，3年工作经验，请帮我推荐北京的年薪50万、WLB好的工作"}
        ],
        temperature=0.7,
        result_format="message",
        stream=True,  # 开启流式输出
        incremental_output=True  # 增量输出，每次只返回新内容
    )
    
    # 逐块接收并打印
    print("回复: ", end="", flush=True)
    full_content = ""
    last_response = None
    
    for response in responses:
        last_response = response
        if response.status_code == 200:
            # 获取增量内容
            content = response.output.choices[0].message.content
            print(content, end="", flush=True)
            full_content += content
        else:
            print(f"\n错误: {response.code} - {response.message}")
            break
    
    print("\n" + "-" * 50)
    if last_response and last_response.status_code == 200:
        print(f"输入 tokens: {last_response.usage.input_tokens}")
        print(f"输出 tokens: {last_response.usage.output_tokens}")

if __name__ == "__main__":
    test_streaming()
