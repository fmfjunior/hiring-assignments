"""Content-based detection and integrity checking of documents.

The mime type comes from the bytes themselves, not from the upstream ``Content-Type``
header: upstream serves its corrupt PDF as ``application/pdf`` too.
"""

import re
from collections.abc import Callable
from dataclasses import dataclass

from app.errors import CorruptDocument, UnsupportedDocument

_PNG_SIGNATURE = b"\x89PNG\r\n\x1a\n"
_PNG_TRAILER = b"IEND\xaeB`\x82"  # IEND chunk type + its fixed CRC

_PDF_SIGNATURE = b"%PDF-"
_PDF_STARTXREF = re.compile(rb"startxref\s+(\d+)\s+%%EOF\s*$")
_PDF_XREF_SECTION = re.compile(rb"xref|\d+\s+\d+\s+obj")  # classic xref table or xref stream
_PDF_TRAILER_WINDOW = 1024


def _is_intact_png(data: bytes) -> bool:
    return data.endswith(_PNG_TRAILER)


def _is_intact_pdf(data: bytes) -> bool:
    """The trailer's ``startxref`` offset must point at the cross-reference section.

    If any bytes before that section were changed, inserted or removed, the offset no longer lines up.
    """
    match = _PDF_STARTXREF.search(data[-_PDF_TRAILER_WINDOW:])
    if match is None:
        return False
    offset = int(match.group(1))
    return offset < len(data) and _PDF_XREF_SECTION.match(data, offset) is not None


@dataclass(frozen=True)
class DocumentType:
    mime_type: str
    extension: str
    signature: bytes
    is_intact: Callable[[bytes], bool]


SUPPORTED_TYPES: tuple[DocumentType, ...] = (
    DocumentType("application/pdf", "pdf", _PDF_SIGNATURE, _is_intact_pdf),
    DocumentType("image/png", "png", _PNG_SIGNATURE, _is_intact_png),
)


@dataclass(frozen=True)
class Document:
    id: int
    type: DocumentType
    content: bytes

    @property
    def filename(self) -> str:
        return f"{self.id}.{self.type.extension}"


def detect_type(data: bytes) -> DocumentType:
    """Return the document's type, or raise if it is unsupported or fails its integrity check."""
    for doc_type in SUPPORTED_TYPES:
        if data.startswith(doc_type.signature):
            if not doc_type.is_intact(data):
                raise CorruptDocument(f"{doc_type.mime_type} failed integrity check ({len(data)} bytes)")
            return doc_type
    raise UnsupportedDocument(f"unrecognised content signature {data[:8]!r}")
