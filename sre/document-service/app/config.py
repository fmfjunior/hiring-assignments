"""Service configuration, read from environment variables."""

import os
from collections.abc import Mapping
from dataclasses import dataclass, fields


@dataclass(frozen=True)
class Settings:
    """Each field can be overridden by the environment variable of the same name in upper case."""

    upstream_url: str = "http://localhost:3000"
    upstream_timeout: float = 5.0
    upstream_attempts: int = 3
    log_level: str = "INFO"
    port: int = 8080

    def __post_init__(self) -> None:
        if self.upstream_attempts < 1:
            raise ValueError("UPSTREAM_ATTEMPTS must be >= 1")
        if self.upstream_timeout <= 0:
            raise ValueError("UPSTREAM_TIMEOUT must be > 0")

    @classmethod
    def from_env(cls, env: Mapping[str, str] = os.environ) -> "Settings":
        # Coerce each value to the type of the field's default, so adding a setting is a one-line change.
        overrides = {
            field.name: type(field.default)(env[field.name.upper()])
            for field in fields(cls)
            if field.name.upper() in env
        }
        return cls(**overrides)
