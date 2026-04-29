"""
OpenAI-compatible DashScope client for Qwen chat models.
"""
import json
from typing import Dict, Generator, List, Optional, Tuple

import httpx


COMPATIBLE_CHAT_COMPLETIONS_URL = (
    "https://dashscope.aliyuncs.com/compatible-mode/v1/chat/completions"
)


class QwenCompatibleClientError(Exception):
    """Raised when the compatible-mode chat API returns an error."""

    def __init__(self, message: str, code: str = "MODEL_ERROR", status_code: Optional[int] = None):
        self.message = message
        self.code = code
        self.status_code = status_code
        super().__init__(message)


def _normalize_usage(usage: Optional[dict]) -> Dict[str, int]:
    usage = usage or {}
    input_tokens = usage.get("input_tokens", usage.get("prompt_tokens", 0)) or 0
    output_tokens = usage.get("output_tokens", usage.get("completion_tokens", 0)) or 0
    total_tokens = usage.get("total_tokens", input_tokens + output_tokens) or 0
    return {
        "input_tokens": int(input_tokens),
        "output_tokens": int(output_tokens),
        "total_tokens": int(total_tokens),
    }


def _extract_error(data: dict, fallback: str) -> Tuple[str, str]:
    error = data.get("error")
    if isinstance(error, dict):
        return (
            str(error.get("code") or data.get("code") or "MODEL_ERROR"),
            str(error.get("message") or fallback),
        )
    return (
        str(data.get("code") or "MODEL_ERROR"),
        str(data.get("message") or fallback),
    )


class QwenCompatibleClient:
    """Small wrapper around DashScope's OpenAI-compatible chat endpoint."""

    def __init__(
        self,
        api_key: str,
        endpoint: str = COMPATIBLE_CHAT_COMPLETIONS_URL,
    ):
        self.api_key = api_key
        self.endpoint = endpoint

    def _headers(self) -> Dict[str, str]:
        return {
            "Authorization": f"Bearer {self.api_key}",
            "Content-Type": "application/json",
        }

    def _payload(
        self,
        *,
        model: str,
        messages: List[dict],
        temperature: float,
        max_tokens: Optional[int],
        stream: bool,
        enable_thinking: bool,
    ) -> dict:
        payload = {
            "model": model,
            "messages": messages,
            "temperature": temperature,
            "stream": stream,
            "enable_thinking": enable_thinking,
        }
        if max_tokens is not None:
            payload["max_tokens"] = max_tokens
        if stream:
            payload["stream_options"] = {"include_usage": True}
        return payload

    def call_chat(
        self,
        *,
        model: str,
        messages: List[dict],
        temperature: float = 0.7,
        max_tokens: Optional[int] = None,
        enable_thinking: bool = False,
        timeout: int = 120,
    ) -> Tuple[str, Dict[str, int]]:
        payload = self._payload(
            model=model,
            messages=messages,
            temperature=temperature,
            max_tokens=max_tokens,
            stream=False,
            enable_thinking=enable_thinking,
        )

        try:
            response = httpx.post(
                self.endpoint,
                headers=self._headers(),
                json=payload,
                timeout=timeout,
            )
        except httpx.HTTPError as exc:
            raise QwenCompatibleClientError(str(exc), status_code=None) from exc

        data = self._parse_response_json(response)
        if response.status_code >= 400 or data.get("error"):
            code, message = _extract_error(data, response.text)
            raise QwenCompatibleClientError(message, code, response.status_code)

        choices = data.get("choices") or []
        if not choices:
            raise QwenCompatibleClientError("Compatible chat API returned no choices")

        message = choices[0].get("message") or {}
        content = message.get("content") or ""
        return content, _normalize_usage(data.get("usage"))

    def stream_chat(
        self,
        *,
        model: str,
        messages: List[dict],
        temperature: float = 0.7,
        max_tokens: Optional[int] = None,
        enable_thinking: bool = False,
        timeout: int = 120,
    ) -> Generator[dict, None, None]:
        payload = self._payload(
            model=model,
            messages=messages,
            temperature=temperature,
            max_tokens=max_tokens,
            stream=True,
            enable_thinking=enable_thinking,
        )
        timeout_config = httpx.Timeout(timeout, connect=10, read=timeout, write=10, pool=10)
        final_usage: Optional[Dict[str, int]] = None
        finish_reason: Optional[str] = None

        try:
            with httpx.Client(timeout=timeout_config) as client:
                with client.stream(
                    "POST",
                    self.endpoint,
                    headers=self._headers(),
                    json=payload,
                ) as response:
                    if response.status_code >= 400:
                        response.read()
                        data = self._parse_response_json(response)
                        code, message = _extract_error(data, response.text)
                        raise QwenCompatibleClientError(message, code, response.status_code)

                    for raw_line in response.iter_lines():
                        if not raw_line:
                            continue
                        line = raw_line.strip()
                        if not line.startswith("data:"):
                            continue

                        event_data = line.removeprefix("data:").strip()
                        if event_data == "[DONE]":
                            yield {
                                "content": "",
                                "done": True,
                                "truncated": finish_reason == "length",
                                "usage": final_usage,
                            }
                            return

                        try:
                            data = json.loads(event_data)
                        except json.JSONDecodeError as exc:
                            raise QwenCompatibleClientError(
                                f"Invalid streaming payload: {event_data[:200]}"
                            ) from exc

                        if data.get("error"):
                            code, message = _extract_error(data, "Compatible chat streaming error")
                            raise QwenCompatibleClientError(message, code)

                        if data.get("usage"):
                            final_usage = _normalize_usage(data.get("usage"))

                        for choice in data.get("choices") or []:
                            finish_reason = choice.get("finish_reason") or finish_reason
                            delta = choice.get("delta") or {}
                            content = delta.get("content")
                            if content:
                                yield {
                                    "content": content,
                                    "done": False,
                                    "truncated": False,
                                    "usage": None,
                                }
        except httpx.HTTPError as exc:
            raise QwenCompatibleClientError(str(exc), status_code=None) from exc

        yield {
            "content": "",
            "done": True,
            "truncated": finish_reason == "length",
            "usage": final_usage,
        }

    @staticmethod
    def _parse_response_json(response: httpx.Response) -> dict:
        try:
            return response.json()
        except json.JSONDecodeError:
            return {"message": response.text}
