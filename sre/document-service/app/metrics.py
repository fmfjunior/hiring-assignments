"""Prometheus metrics. Every metric the service exposes is defined here."""

from prometheus_client import Counter, Histogram

HTTP_REQUESTS = Counter(
    "http_requests_total",
    "HTTP requests handled, by route template (not raw path, to bound cardinality).",
    ["method", "route", "status"],
)
HTTP_REQUEST_DURATION = Histogram(
    "http_request_duration_seconds",
    "Time spent handling HTTP requests.",
    ["method", "route"],
)
UPSTREAM_REQUEST_DURATION = Histogram(
    "upstream_request_duration_seconds",
    "Time spent waiting for the upstream document service, per attempt.",
)
UPSTREAM_FAILURES = Counter(
    "upstream_failures_total",
    "Failed upstream attempts, by reason (includes attempts that were later retried).",
    ["reason"],
)
DOCUMENTS_SERVED = Counter(
    "documents_served_total",
    "Documents successfully served, by mime type.",
    ["mime_type"],
)


def observe_request(method: str, route: str, status: int, duration: float) -> None:
    HTTP_REQUESTS.labels(method, route, str(status)).inc()
    HTTP_REQUEST_DURATION.labels(method, route).observe(duration)
