import pytest

from app.documents import detect_type
from app.errors import CorruptDocument, UnsupportedDocument
from tests.conftest import CORRUPT_PDF, VALID_PDF, VALID_PNG


@pytest.mark.parametrize(
    ("data", "expected_mime"),
    [(VALID_PDF, "application/pdf"), (VALID_PNG, "image/png")],
    ids=["pdf", "png"],
)
def test_detects_valid_documents(data: bytes, expected_mime: str) -> None:
    assert detect_type(data).mime_type == expected_mime


@pytest.mark.parametrize(
    "data",
    [
        CORRUPT_PDF,  # the upstream's deliberately corrupt file
        VALID_PDF[:-100],  # truncated: trailer missing
        VALID_PNG[:-20],  # truncated: IEND chunk missing
        VALID_PDF.replace(b"startxref\n12787", b"startxref\n99999999"),  # offset beyond end of file
    ],
    ids=["upstream-corrupt-pdf", "truncated-pdf", "truncated-png", "xref-offset-out-of-range"],
)
def test_rejects_corrupt_documents(data: bytes) -> None:
    with pytest.raises(CorruptDocument):
        detect_type(data)


@pytest.mark.parametrize("data", [b"", b"<html>oops</html>", b"GIF89a..."], ids=["empty", "html", "gif"])
def test_rejects_unsupported_documents(data: bytes) -> None:
    with pytest.raises(UnsupportedDocument):
        detect_type(data)
