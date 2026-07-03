"""Error types for Jojo tool calling."""
from typing import Optional


class ToolCallingError(Exception):
    error_code = "TOOL_EXECUTION_FAILED"
    recoverable = True
    suggested_action: Optional[str] = None

    def __init__(self, message: str, error_code: Optional[str] = None):
        self.message = message
        if error_code:
            self.error_code = error_code
        super().__init__(message)

    def to_dict(self) -> dict:
        return {
            "error_code": self.error_code,
            "message": self.message,
            "recoverable": self.recoverable,
            "suggested_action": self.suggested_action,
        }


class ToolNotFoundError(ToolCallingError):
    error_code = "TOOL_NOT_FOUND"
    recoverable = False


class ToolDisabledError(ToolCallingError):
    error_code = "TOOL_DISABLED"
    recoverable = False


class ToolValidationError(ToolCallingError):
    error_code = "TOOL_VALIDATION_FAILED"
    recoverable = True
    suggested_action = "Ask user for the missing or invalid tool input."


class ToolPolicyDeniedError(ToolCallingError):
    error_code = "TOOL_POLICY_DENIED"
    recoverable = False


class ToolApprovalRequiredError(ToolCallingError):
    error_code = "TOOL_APPROVAL_REQUIRED"
    recoverable = True
    suggested_action = "Ask user to approve or cancel the proposed action."


class ToolExecutionError(ToolCallingError):
    error_code = "TOOL_EXECUTION_FAILED"
    recoverable = True


class ToolTimeoutError(ToolCallingError):
    error_code = "TOOL_TIMEOUT"
    recoverable = True
