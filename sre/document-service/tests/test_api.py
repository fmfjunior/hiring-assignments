import httpx
import pytest

from tests.conftest import CORRUPT_PDF, VALID_PDF, VALID_PNG, FakeUpstream


@pytest.mark.parametrize(
    ("body", "mime", "filename"),
    [(VALID_PDF, "application/pdf", "42.pdf"), (VALID_PNG, "image/png", "42.png")],
    ids=["pdf", "png"],
)
def test_serves_document_with_correct_mime_type(make_client, body, mime, filename) -> None:
    upstream = FakeUpstream(body)
    response = make_client(upstream).get("/42")

    assert response.status_code == 200
    assert response.headers["content-type"] == mime
    assert response.headers["content-disposition"] == f'inline; filename="{filename}"'
    assert response.content == body
    assert upstream.requests[0].url.path == "/42"


def test_mime_type_comes_from_content_not_upstream_header(make_client) -> None:
    upstream = FakeUpstream(httpx.Response(200, content=VALID_PNG, headers={"Content-Type": "application/pdf"}))
    assert make_client(upstream).get("/1").headers["content-type"] == "image/png"


def test_retries_corrupt_document_then_succeeds(make_client) -> None:
    upstream = FakeUpstream(CORRUPT_PDF, VALID_PDF)
    response = make_client(upstream, upstream_attempts=2).get("/7")

    assert response.status_code == 200
    assert response.content == VALID_PDF
    assert len(upstream.requests) == 2


@pytest.mark.parametrize(
    ("outcome", "status", "reason"),
    [
        (CORRUPT_PDF, 502, "corrupt_document"),
        (b"not a document", 502, "unsupported_document"),
        (httpx.Response(500), 502, "upstream_bad_status"),
        (httpx.ReadTimeout("slow"), 504, "upstream_timeout"),
        (httpx.ConnectError("refused"), 503, "upstream_unavailable"),
    ],
    ids=["corrupt", "unsupported", "bad-status", "timeout", "unavailable"],
)
def test_fails_safe_after_exhausting_attempts(make_client, outcome, status, reason) -> None:
    upstream = FakeUpstream(outcome)
    response = make_client(upstream, upstream_attempts=3).get("/1")

    assert response.status_code == status
    assert response.headers["content-type"] == "application/json"
    assert response.json()["error"] == reason
    assert len(upstream.requests) == 3


@pytest.mark.parametrize("path", ["/abc", "/-1", "/1.5"])
def test_rejects_non_integer_ids(make_client, path) -> None:
    upstream = FakeUpstream(VALID_PDF)
    assert make_client(upstream).get(path).status_code == 404
    assert upstream.requests == []


def test_health_does_not_depend_on_upstream(make_client) -> None:
    response = make_client(FakeUpstream(httpx.ConnectError("down"))).get("/health")
    assert response.status_code == 200
    assert response.json() == {"status": "ok"}


@pytest.mark.parametrize(
    ("outcome", "status"),
    [(VALID_PNG, 200), (httpx.Response(503), 503), (httpx.ConnectError("down"), 503)],
    ids=["reachable", "upstream-5xx", "upstream-down"],
)
def test_readiness_reflects_upstream(make_client, outcome, status) -> None:
    assert make_client(FakeUpstream(outcome)).get("/ready").status_code == status


def test_request_id_is_propagated_or_generated(make_client) -> None:
    client = make_client(FakeUpstream(VALID_PDF))
    assert client.get("/health", headers={"X-Request-ID": "abc-123"}).headers["x-request-id"] == "abc-123"
    assert client.get("/health").headers["x-request-id"]


def test_metrics_use_route_template_not_raw_id(make_client) -> None:
    client = make_client(FakeUpstream(VALID_PDF))
    client.get("/987654")
    body = client.get("/metrics").text

    assert 'http_requests_total{method="GET",route="/{doc_id:int}",status="200"}' in body
    assert "987654" not in body
    assert 'documents_served_total{mime_type="application/pdf"}' in body
    assert "upstream_request_duration_seconds" in body
