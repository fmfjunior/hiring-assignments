from collections.abc import Callable, Iterator
from pathlib import Path

import httpx
import pytest
from fastapi.testclient import TestClient

from app.config import Settings
from app.main import create_app

FIXTURES = Path(__file__).parent / "fixtures"


def fixture_bytes(name: str) -> bytes:
    return (FIXTURES / name).read_bytes()


VALID_PDF = fixture_bytes("dummy.pdf")
VALID_PNG = fixture_bytes("dummy.png")
CORRUPT_PDF = fixture_bytes("corrupt-dummy.pdf")


class FakeUpstream:
    """An httpx transport handler that replays scripted outcomes in order, then repeats the last one.

    An outcome is either ``bytes`` (returned as a 200 response), an ``httpx.Response`` or an exception to raise.
    """

    def __init__(self, *outcomes: bytes | httpx.Response | Exception) -> None:
        self._outcomes = list(outcomes)
        self.requests: list[httpx.Request] = []

    def __call__(self, request: httpx.Request) -> httpx.Response:
        self.requests.append(request)
        outcome = self._outcomes.pop(0) if len(self._outcomes) > 1 else self._outcomes[0]
        if isinstance(outcome, Exception):
            raise outcome
        if isinstance(outcome, bytes):
            return httpx.Response(200, content=outcome)
        return outcome


@pytest.fixture
def make_client() -> Iterator[Callable[..., TestClient]]:
    """Factory fixture: ``make_client(FakeUpstream(...), upstream_attempts=1)`` gives a started TestClient."""
    clients: list[TestClient] = []

    def _make(upstream: FakeUpstream, **settings: object) -> TestClient:
        app = create_app(Settings(upstream_url="http://upstream.test", **settings), httpx.MockTransport(upstream))
        client = TestClient(app)
        client.__enter__()  # runs the lifespan, which creates the upstream client
        clients.append(client)
        return client

    yield _make
    for client in clients:
        client.__exit__(None, None, None)
