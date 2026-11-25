"""HTTP API: document endpoint, health probes and Prometheus metrics."""

import logging
import time
from collections.abc import AsyncIterator
from contextlib import asynccontextmanager
from uuid import uuid4

import httpx
from fastapi import FastAPI, Request, Response
from fastapi.responses import JSONResponse
from prometheus_client import CONTENT_TYPE_LATEST, generate_latest

from app import metrics
from app.config import Settings
from app.errors import DocumentError
from app.logging_config import request_id_var
from app.upstream import DocumentClient

logger = logging.getLogger(__name__)

REQUEST_ID_HEADER = "X-Request-ID"
# Probe and scrape traffic is high-volume and low-value, so it is logged at DEBUG.
_QUIET_ROUTES = frozenset({"/health", "/ready", "/metrics"})


def _route_template(request: Request) -> str:
    route = request.scope.get("route")
    return getattr(route, "path", "unmatched")


def create_app(settings: Settings | None = None, transport: httpx.AsyncBaseTransport | None = None) -> FastAPI:
    """Build the app. Pass ``transport`` to swap the network for a fake upstream in tests."""
    settings = settings or Settings.from_env()

    @asynccontextmanager
    async def lifespan(app: FastAPI) -> AsyncIterator[None]:
        async with httpx.AsyncClient(
            base_url=settings.upstream_url, timeout=settings.upstream_timeout, transport=transport
        ) as http:
            app.state.documents = DocumentClient(http, attempts=settings.upstream_attempts)
            logger.info("service started", extra={"upstream_url": settings.upstream_url})
            yield

    app = FastAPI(title="document-service", lifespan=lifespan)

    @app.middleware("http")
    async def observe(request: Request, call_next) -> Response:
        request_id = request.headers.get(REQUEST_ID_HEADER) or uuid4().hex
        request_id_var.set(request_id)
        status = 500  # recorded if the handler raises unexpectedly
        start = time.perf_counter()
        try:
            response = await call_next(request)
            status = response.status_code
            response.headers[REQUEST_ID_HEADER] = request_id
            return response
        finally:
            duration = time.perf_counter() - start
            route = _route_template(request)
            metrics.observe_request(request.method, route, status, duration)
            logger.log(
                logging.DEBUG if route in _QUIET_ROUTES else logging.INFO,
                "request handled",
                extra={
                    "method": request.method,
                    "path": request.url.path,
                    "status": status,
                    "duration_ms": round(duration * 1000, 2),
                },
            )

    @app.exception_handler(DocumentError)
    async def on_document_error(request: Request, exc: DocumentError) -> JSONResponse:
        # Fail safe: respond with a clear error status and never pass bad content through.
        logger.error("document request failed", extra={"reason": exc.reason, "detail": str(exc)})
        return JSONResponse({"error": exc.reason, "detail": exc.public_message}, status_code=exc.status_code)

    @app.get("/health")
    async def health() -> dict[str, str]:
        """Liveness: the process is up and serving HTTP."""
        return {"status": "ok"}

    @app.get("/ready")
    async def ready(request: Request) -> JSONResponse:
        """Readiness: the upstream document service is reachable."""
        if await request.app.state.documents.is_reachable():
            return JSONResponse({"status": "ready"})
        return JSONResponse({"status": "upstream_unreachable"}, status_code=503)

    @app.get("/metrics")
    async def prometheus_metrics() -> Response:
        return Response(generate_latest(), media_type=CONTENT_TYPE_LATEST)

    @app.get("/{doc_id:int}")
    async def get_document(doc_id: int, request: Request) -> Response:
        document = await request.app.state.documents.fetch(doc_id)
        metrics.DOCUMENTS_SERVED.labels(document.type.mime_type).inc()
        logger.info(
            "document served",
            extra={"doc_id": doc_id, "mime_type": document.type.mime_type, "size_bytes": len(document.content)},
        )
        return Response(
            content=document.content,
            media_type=document.type.mime_type,
            headers={"Content-Disposition": f'inline; filename="{document.filename}"'},
        )

    return app
