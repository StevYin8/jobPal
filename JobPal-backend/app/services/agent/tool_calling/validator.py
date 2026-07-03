"""Small JSON Schema validator used at the tool boundary.

The engine intentionally validates a conservative subset of JSON Schema so the
LLM never bypasses required fields, enums, type checks, or size limits.
"""
from copy import deepcopy
from datetime import datetime
from typing import Any, Dict

from app.services.agent.tool_calling.errors import ToolValidationError


def validate_json_schema(schema: Dict[str, Any], payload: Dict[str, Any]) -> Dict[str, Any]:
    if not isinstance(payload, dict):
        raise ToolValidationError("Tool arguments must be a JSON object.")
    if not schema:
        return dict(payload)
    return _validate_object(schema, deepcopy(payload), "$")


def _validate_object(schema: Dict[str, Any], value: Any, path: str) -> Dict[str, Any]:
    if not isinstance(value, dict):
        raise ToolValidationError(f"{path} must be an object.")

    properties = schema.get("properties") or {}
    required = schema.get("required") or []
    for key in required:
        if key not in value or value.get(key) is None:
            raise ToolValidationError(f"Missing required field: {key}")

    if schema.get("additionalProperties") is False:
        extra = sorted(set(value) - set(properties))
        if extra:
            raise ToolValidationError(f"Unexpected field: {extra[0]}")

    for key, prop_schema in properties.items():
        if key not in value:
            if "default" in prop_schema:
                value[key] = deepcopy(prop_schema["default"])
            continue
        value[key] = _validate_value(prop_schema, value[key], f"{path}.{key}")
    return value


def _validate_value(schema: Dict[str, Any], value: Any, path: str) -> Any:
    expected = schema.get("type")
    if expected == "object":
        return _validate_object(schema, value, path)
    if expected == "array":
        if not isinstance(value, list):
            raise ToolValidationError(f"{path} must be an array.")
        min_items = schema.get("minItems")
        max_items = schema.get("maxItems")
        if min_items is not None and len(value) < int(min_items):
            raise ToolValidationError(f"{path} must contain at least {min_items} item(s).")
        if max_items is not None and len(value) > int(max_items):
            raise ToolValidationError(f"{path} must contain at most {max_items} item(s).")
        item_schema = schema.get("items") or {}
        return [_validate_value(item_schema, item, f"{path}[{index}]") for index, item in enumerate(value)]
    if expected == "string":
        if not isinstance(value, str):
            raise ToolValidationError(f"{path} must be a string.")
        min_length = schema.get("minLength")
        max_length = schema.get("maxLength")
        if min_length is not None and len(value) < int(min_length):
            raise ToolValidationError(f"{path} must be at least {min_length} character(s).")
        if max_length is not None and len(value) > int(max_length):
            raise ToolValidationError(f"{path} must be at most {max_length} character(s).")
        if schema.get("format") == "date-time":
            try:
                datetime.fromisoformat(value.replace("Z", "+00:00"))
            except ValueError:
                raise ToolValidationError(f"{path} must be an ISO date-time string.")
    elif expected == "integer":
        if not isinstance(value, int) or isinstance(value, bool):
            raise ToolValidationError(f"{path} must be an integer.")
        _validate_numeric_bounds(schema, value, path)
    elif expected == "number":
        if not isinstance(value, (int, float)) or isinstance(value, bool):
            raise ToolValidationError(f"{path} must be a number.")
        _validate_numeric_bounds(schema, value, path)
    elif expected == "boolean":
        if not isinstance(value, bool):
            raise ToolValidationError(f"{path} must be a boolean.")

    enum = schema.get("enum")
    if enum is not None and value not in enum:
        raise ToolValidationError(f"{path} must be one of: {', '.join(str(item) for item in enum)}")
    return value


def _validate_numeric_bounds(schema: Dict[str, Any], value: Any, path: str) -> None:
    minimum = schema.get("minimum")
    maximum = schema.get("maximum")
    if minimum is not None and value < minimum:
        raise ToolValidationError(f"{path} must be >= {minimum}.")
    if maximum is not None and value > maximum:
        raise ToolValidationError(f"{path} must be <= {maximum}.")
