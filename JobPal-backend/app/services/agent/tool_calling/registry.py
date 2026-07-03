"""Tool registry and BaseTool contract for Jojo."""
from abc import ABC, abstractmethod
from typing import Any, Dict, Iterable, List, Optional

from app.services.agent.tool_calling.errors import ToolDisabledError, ToolNotFoundError
from app.services.agent.tool_calling.schemas import ToolExecutionContext, ToolSpec, ToolStatus


class BaseTool(ABC):
    spec: ToolSpec

    @abstractmethod
    def execute(self, arguments: Dict[str, Any], context: ToolExecutionContext) -> Dict[str, Any]:
        """Execute the tool and return a normalized payload.

        Implementations return a dict with optional keys:
        result, summary, sources, warnings, metadata, legacy_output.
        """


class ToolRegistry:
    def __init__(self, tools: Optional[Iterable[BaseTool]] = None):
        self._tools: Dict[str, BaseTool] = {}
        self._aliases: Dict[str, str] = {}
        for tool in tools or []:
            self.register(tool)

    def register(self, tool: BaseTool) -> None:
        key = self._key(tool.spec.name, tool.spec.version)
        self._tools[key] = tool
        self._aliases[tool.spec.name] = tool.spec.name
        for alias in tool.spec.aliases:
            self._aliases[alias] = tool.spec.name

    def get(self, name: str, version: Optional[str] = None, include_disabled: bool = False) -> BaseTool:
        canonical_name = self.canonical_name(name)
        if version:
            tool = self._tools.get(self._key(canonical_name, version))
            if not tool:
                raise ToolNotFoundError(f"Tool not found: {name}:{version}")
        else:
            candidates = [tool for tool in self._tools.values() if tool.spec.name == canonical_name]
            if not candidates:
                raise ToolNotFoundError(f"Tool not found: {name}")
            tool = sorted(candidates, key=lambda item: item.spec.version)[-1]
        if not include_disabled and tool.spec.status != ToolStatus.ACTIVE:
            raise ToolDisabledError(f"Tool is disabled: {tool.spec.name}")
        return tool

    def canonical_name(self, name: str) -> str:
        canonical_name = self._aliases.get(name)
        if not canonical_name:
            raise ToolNotFoundError(f"Tool not found: {name}")
        return canonical_name

    def list_tools(
        self,
        category: Optional[str] = None,
        status: Optional[str] = None,
        model_visible_only: bool = False,
    ) -> List[Dict[str, Any]]:
        result = []
        for tool in sorted(self._tools.values(), key=lambda item: (item.spec.category, item.spec.name, item.spec.version)):
            spec = tool.spec
            if category and spec.category != category:
                continue
            if status and spec.status.value != status:
                continue
            if model_visible_only and not spec.model_visible:
                continue
            result.append(spec.to_dict(model_visible_only=model_visible_only))
        return result

    def list_for_model(self) -> List[Dict[str, Any]]:
        return self.list_tools(status=ToolStatus.ACTIVE.value, model_visible_only=True)

    def aliases_for(self, name: str) -> List[str]:
        canonical = self.canonical_name(name)
        tool = self.get(canonical)
        return list(tool.spec.aliases)

    @staticmethod
    def _key(name: str, version: str) -> str:
        return f"{name}:{version}"
