import pytest

from app.config import Settings


def test_defaults_when_env_is_empty() -> None:
    assert Settings.from_env({}) == Settings()


def test_env_values_are_coerced_to_field_types() -> None:
    settings = Settings.from_env({"UPSTREAM_URL": "http://dummy:3000", "UPSTREAM_TIMEOUT": "1.5", "UPSTREAM_ATTEMPTS": "2"})
    assert settings.upstream_url == "http://dummy:3000"
    assert settings.upstream_timeout == 1.5
    assert settings.upstream_attempts == 2


@pytest.mark.parametrize("env", [{"UPSTREAM_ATTEMPTS": "0"}, {"UPSTREAM_TIMEOUT": "0"}, {"PORT": "not-a-number"}])
def test_invalid_values_fail_fast(env) -> None:
    with pytest.raises(ValueError):
        Settings.from_env(env)
