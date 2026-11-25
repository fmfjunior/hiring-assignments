"""Failure modes when fetching a document.

Each error carries its own HTTP status and a stable ``reason`` label, which is used for
the API response, the logs and the metrics. All three are handled in one place.
"""


class DocumentError(Exception):
    status_code = 502
    reason = "upstream_error"
    public_message = "The document could not be retrieved."


class UpstreamUnavailable(DocumentError):
    status_code = 503
    reason = "upstream_unavailable"
    public_message = "The document backend is unavailable."


class UpstreamTimeout(DocumentError):
    status_code = 504
    reason = "upstream_timeout"
    public_message = "The document backend did not respond in time."


class UpstreamBadStatus(DocumentError):
    reason = "upstream_bad_status"


class UnsupportedDocument(DocumentError):
    reason = "unsupported_document"
    public_message = "The backend returned a document of an unsupported type."


class CorruptDocument(DocumentError):
    reason = "corrupt_document"
    public_message = "The backend returned a corrupt document."
