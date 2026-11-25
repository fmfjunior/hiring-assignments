"""Client for the upstream ``dummy-pdf-or-png`` service."""

import logging

import httpx

from app import metrics
from app.documents import Document, detect_type
from app.errors import DocumentError, UpstreamBadStatus, UpstreamTimeout, UpstreamUnavailable

logger = logging.getLogger(__name__)


class DocumentClient:
    def __init__(self, http: httpx.AsyncClient, attempts: int) -> None:
        self._http = http
        self._attempts = attempts

    async def fetch(self, doc_id: int) -> Document:
        """Fetch and validate a document, retrying on any failure up to the configured attempts.

        Never returns unvalidated content: if every attempt fails, the last error is raised.
        """
        for attempt in range(1, self._attempts + 1):
            try:
                return await self._fetch_once(doc_id)
            except DocumentError as exc:
                metrics.UPSTREAM_FAILURES.labels(exc.reason).inc()
                logger.warning(
                    "upstream attempt failed",
                    extra={"doc_id": doc_id, "attempt": attempt, "reason": exc.reason, "detail": str(exc)},
                )
                if attempt == self._attempts:
                    raise
        raise AssertionError("unreachable")  # loop always returns or raises

    async def is_reachable(self) -> bool:
        try:
            response = await self._http.get("/")
        except httpx.HTTPError:
            return False
        return response.status_code < 500

    async def _fetch_once(self, doc_id: int) -> Document:
        try:
            with metrics.UPSTREAM_REQUEST_DURATION.time():
                response = await self._http.get(f"/{doc_id}")
        except httpx.TimeoutException as exc:
            raise UpstreamTimeout(repr(exc)) from exc
        except httpx.TransportError as exc:
            raise UpstreamUnavailable(repr(exc)) from exc

        if response.status_code != httpx.codes.OK:
            raise UpstreamBadStatus(f"upstream returned HTTP {response.status_code}")

        return Document(id=doc_id, type=detect_type(response.content), content=response.content)
