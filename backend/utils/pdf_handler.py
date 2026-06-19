"""PDF splitting: page 1 → identity file, pages 2+ → content file."""
import io
from PyPDF2 import PdfReader, PdfWriter


def split_pdf(pdf_bytes: bytes) -> tuple[bytes, bytes]:
    """
    Split a PDF into two parts:
        identity_bytes  – first page (student cover / identity page)
        content_bytes   – remaining pages (answer content)

    Returns (identity_bytes, content_bytes).
    If the PDF has only one page the content_bytes will be the same as identity.
    """
    reader = PdfReader(io.BytesIO(pdf_bytes))
    total = len(reader.pages)

    identity_writer = PdfWriter()
    identity_writer.add_page(reader.pages[0])
    identity_buf = io.BytesIO()
    identity_writer.write(identity_buf)

    content_writer = PdfWriter()
    if total > 1:
        for page in reader.pages[1:]:
            content_writer.add_page(page)
    else:
        content_writer.add_page(reader.pages[0])

    content_buf = io.BytesIO()
    content_writer.write(content_buf)

    return identity_buf.getvalue(), content_buf.getvalue()
