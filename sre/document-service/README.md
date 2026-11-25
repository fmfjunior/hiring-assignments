# document-service

`GET /{id}` fetches a document from [`dummy-pdf-or-png`](../dummy-pdf-or-png), checks that it is intact,
and returns it with the correct mime type.

## Endpoints

| Path        | Purpose                                                                    |
|-------------|----------------------------------------------------------------------------|
| `GET /{id}` | Returns the document (`application/pdf` or `image/png`). `id` must be a non-negative integer, anything else returns 404. |
| `/health`   | Liveness check. Returns 200 whenever the process is serving. Does not depend on upstream. |
| `/ready`    | Readiness check. Returns 200 if upstream is reachable, 503 if not.         |
| `/metrics`  | Prometheus metrics.                                                        |

## Failing safe

The mime type comes from the file's **content**, never from the upstream `Content-Type` header. Upstream
serves its corrupt PDF as `application/pdf` too. The service checks two things:

* **PDF**: the `startxref` offset in the trailer must point at the cross-reference section. The corrupt
  file has damaged bytes in its body, so that offset lands on garbage.
* **PNG**: the file must start with the PNG signature and end with the `IEND` chunk.

When a check fails, or upstream errors or times out, the service retries. It tries up to `UPSTREAM_ATTEMPTS`
times in total. If every attempt fails, it returns a JSON error and **never passes unverified bytes through**:

| Failure                          | Status | `error`                |
|----------------------------------|--------|------------------------|
| Corrupt document                 | 502    | `corrupt_document`     |
| Unrecognised content             | 502    | `unsupported_document` |
| Upstream returned a non-200      | 502    | `upstream_bad_status`  |
| Upstream timed out               | 504    | `upstream_timeout`     |
| Upstream unreachable             | 503    | `upstream_unavailable` |

## Observability

* **Logs**: JSON lines on stdout. Each line includes a `request_id`, taken from `X-Request-ID` or generated
  if the header is missing, and returned in the response. Probe and scrape requests are logged at DEBUG.
* **Metrics**:
  * `http_requests_total{method,route,status}`
  * `http_request_duration_seconds{method,route}`
  * `upstream_request_duration_seconds`
  * `upstream_failures_total{reason}`
  * `documents_served_total{mime_type}`

  `route` is the route template (`/{doc_id:int}`), not the raw path, so arbitrary IDs can't blow up
  label cardinality.

## Configuration

Set these as environment variables:

| Variable            | Default                 |
|---------------------|-------------------------|
| `UPSTREAM_URL`      | `http://localhost:3000` |
| `UPSTREAM_TIMEOUT`  | `5.0` (seconds)         |
| `UPSTREAM_ATTEMPTS` | `3`                     |
| `LOG_LEVEL`         | `INFO`                  |
| `PORT`              | `8080`                  |

Invalid values stop the service at startup.

## Development

```bash
python -m venv .venv && . .venv/bin/activate   # Windows: .venv\Scripts\activate
pip install -r requirements-dev.txt
pytest                                         # run the tests
python -m app                                  # run the service locally

docker build --target test .                   # run the tests in Docker; the build fails if a test fails
docker compose -f ../docker-compose.yml up --build   # run with the real dummy upstream, then: curl -i localhost:8080/1
```

## Layout

```
app/
  config.py          settings loaded from env, typed from the defaults
  errors.py          failure modes, each with its HTTP status and metric/log reason
  documents.py       content type detection and integrity checks (one table of supported types)
  upstream.py        upstream client with retries
  metrics.py         all Prometheus metrics
  logging_config.py  JSON log formatter with request ID
  main.py            app factory and routes; the upstream transport can be injected for tests
tests/               unit and API tests against a fake upstream (fixtures are the real sample files)
```

## Production improvements

* Retry with backoff and jitter, plus a circuit breaker so a failing upstream isn't hammered.
* Cap upstream response size and stream large documents instead of buffering them.
* Validate PDFs fully (e.g. with `pypdf`) if the structural check proves too lenient.
* Add OpenTelemetry tracing across the upstream call.
