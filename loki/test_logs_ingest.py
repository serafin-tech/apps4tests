#!/usr/bin/env python3
"""Tests for the MikroTik log shipper."""

from __future__ import annotations

import logging
from pathlib import Path
import tempfile
import unittest

from logs_ingest import format_rfc5424_message, parse_mikrotik_timestamp, ship_logs


class RecordingHandler(logging.Handler):
    """Capture emitted log messages for assertions."""

    def __init__(self) -> None:
        """Initialize the captured-message list."""
        super().__init__()
        self.messages: list[str] = []

    def emit(self, record: logging.LogRecord) -> None:
        """Store a formatted log record."""
        self.messages.append(record.getMessage())


class LogsIngestTests(unittest.TestCase):
    """Test RFC 5424 formatting and line shipping."""

    def test_format_rfc5424_message_preserves_mikrotik_line(self) -> None:
        """RFC 5424 header should precede the original MikroTik message."""
        mikrotik_line = "Oct/03/2026 20:39:33 dns local query: #1766322"

        self.assertEqual(
            format_rfc5424_message(mikrotik_line),
            "1 2026-10-03T20:39:33+02:00 - logs_ingest - - - "
            "Oct/03/2026 20:39:33 dns local query: #1766322",
        )

    def test_parse_mikrotik_timestamp_uses_winter_offset(self) -> None:
        """Timezone conversion should account for the date's daylight saving offset."""
        timestamp = parse_mikrotik_timestamp(
            "Jan/15/2026 08:10:11 dns query", "Europe/Warsaw"
        )

        self.assertEqual(timestamp.isoformat(), "2026-01-15T08:10:11+01:00")

    def test_format_rfc5424_message_rejects_missing_timestamp(self) -> None:
        """Malformed lines should not silently receive the import timestamp."""
        with self.assertRaisesRegex(ValueError, "does not start"):
            format_rfc5424_message("dns local query: #1766322")

    def test_ship_logs_emits_rfc5424_payload(self) -> None:
        """Non-empty source lines should be wrapped before shipment."""
        handler = RecordingHandler()
        logger = logging.getLogger("test_logs_ingest_shipper")
        logger.handlers.clear()
        logger.addHandler(handler)
        logger.setLevel(logging.INFO)
        logger.propagate = False

        with tempfile.TemporaryDirectory() as temporary_directory:
            source_file = Path(temporary_directory) / "dns.0.txt"
            source_file.write_text(
                "Oct/03/2026 20:39:33 dns query\n\n",
                encoding="utf-8",
            )

            shipped_count = ship_logs([source_file], logger, None, False)

        self.assertEqual(shipped_count, 1)
        self.assertEqual(
            handler.messages,
            [
                "1 2026-10-03T20:39:33+02:00 - logs_ingest - - - "
                "Oct/03/2026 20:39:33 dns query"
            ],
        )


if __name__ == "__main__":
    unittest.main()
