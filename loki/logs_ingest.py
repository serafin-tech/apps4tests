#!/usr/bin/env python3
"""Ship MikroTik log files to Alloy with their original timestamps."""

from __future__ import annotations

import argparse
from datetime import datetime
import logging
from logging.handlers import SysLogHandler
from pathlib import Path
import re
import socket
from typing import Final
from zoneinfo import ZoneInfo, ZoneInfoNotFoundError

LOGGER = logging.getLogger(__name__)
DEFAULT_TIMEZONE: Final = "Europe/Warsaw"
MIKROTIK_TIMESTAMP_PATTERN: Final = re.compile(
    r"^(?P<month>[A-Z][a-z]{2})/"
    r"(?P<day>\d{2})/"
    r"(?P<year>\d{4}) "
    r"(?P<hour>\d{2}):"
    r"(?P<minute>\d{2}):"
    r"(?P<second>\d{2})(?:\s|$)"
)
MONTH_NUMBERS: Final[dict[str, int]] = {
    "Jan": 1,
    "Feb": 2,
    "Mar": 3,
    "Apr": 4,
    "May": 5,
    "Jun": 6,
    "Jul": 7,
    "Aug": 8,
    "Sep": 9,
    "Oct": 10,
    "Nov": 11,
    "Dec": 12,
}


def parse_arguments() -> argparse.Namespace:
    """Parse command-line arguments."""
    script_dir = Path(__file__).resolve().parent
    parser = argparse.ArgumentParser(
        description=(
            "Read MikroTik logs from files and ship each raw line through syslog "
            "to Alloy."
        )
    )
    parser.add_argument(
        "--logs-glob",
        default=str(script_dir / "logs" / "dns.*.txt"),
        help="Glob pattern for source log files.",
    )
    parser.add_argument(
        "--alloy-host",
        default="127.0.0.1",
        help="Alloy syslog listener host.",
    )
    parser.add_argument(
        "--alloy-port",
        type=int,
        default=1515,
        help="Alloy file-import syslog listener port.",
    )
    parser.add_argument(
        "--protocol",
        choices=("udp", "tcp"),
        default="udp",
        help="Syslog transport protocol.",
    )
    parser.add_argument(
        "--timezone",
        default=DEFAULT_TIMEZONE,
        help="Timezone represented by timestamps in the MikroTik logs.",
    )
    parser.add_argument(
        "--max-lines",
        type=int,
        default=None,
        help="Optional limit of shipped non-empty lines.",
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="Read files and count lines without sending.",
    )
    parser.add_argument(
        "--log-level",
        default="INFO",
        choices=("DEBUG", "INFO", "WARNING", "ERROR"),
        help="Script log verbosity.",
    )
    return parser.parse_args()


def configure_logging(level_name: str) -> None:
    """Configure script logging."""
    logging.basicConfig(
        level=getattr(logging, level_name),
        format="%(asctime)s %(levelname)s %(message)s",
    )


def _file_sort_key(path: Path) -> tuple[int, str]:
    """Sort rotated files from oldest to newest."""
    match = re.search(r"\.(\d+)\.txt$", path.name)
    if match is None:
        return (0, path.name)
    return (-int(match.group(1)), path.name)


def build_source_file_list(logs_glob: str) -> list[Path]:
    """Build sorted list of source files matching a glob pattern."""
    pattern_path = Path(logs_glob)
    if pattern_path.is_absolute():
        root = Path(pattern_path.anchor)
        relative_pattern = pattern_path.as_posix().lstrip("/")
        matched_paths = root.glob(relative_pattern)
    else:
        matched_paths = Path().glob(logs_glob)

    file_paths = sorted(matched_paths, key=_file_sort_key)
    if not file_paths:
        raise FileNotFoundError(f"No files matched logs glob: {logs_glob}")
    return file_paths


def create_syslog_logger(host: str, port: int, protocol: str) -> logging.Logger:
    """Create logger configured with a SysLogHandler."""
    sock_type = socket.SOCK_DGRAM if protocol == "udp" else socket.SOCK_STREAM
    syslog_handler = SysLogHandler(address=(host, port), socktype=sock_type)
    syslog_handler.setFormatter(logging.Formatter("%(message)s"))

    shipper_logger = logging.getLogger("logs_ingest_shipper")
    shipper_logger.setLevel(logging.INFO)
    shipper_logger.propagate = False
    shipper_logger.handlers.clear()
    shipper_logger.addHandler(syslog_handler)
    return shipper_logger


def parse_mikrotik_timestamp(message: str, timezone_name: str) -> datetime:
    """Parse the timezone-naive timestamp prefix used by MikroTik logs."""
    match = MIKROTIK_TIMESTAMP_PATTERN.match(message)
    if match is None:
        raise ValueError(
            "log line does not start with a MikroTik timestamp "
            "(expected MMM/DD/YYYY HH:MM:SS)"
        )

    try:
        month = MONTH_NUMBERS[match["month"]]
        timezone = ZoneInfo(timezone_name)
        timestamp = datetime(
            int(match["year"]),
            month,
            int(match["day"]),
            int(match["hour"]),
            int(match["minute"]),
            int(match["second"]),
            tzinfo=timezone,
        )
    except KeyError as error:
        raise ValueError(f"unsupported month abbreviation: {match['month']}") from error
    except ZoneInfoNotFoundError as error:
        raise ValueError(f"unknown IANA timezone: {timezone_name}") from error
    except ValueError as error:
        raise ValueError(f"invalid MikroTik timestamp: {error}") from error

    return timestamp


def format_rfc5424_message(
    message: str, timezone_name: str = DEFAULT_TIMEZONE
) -> str:
    """Wrap a MikroTik log line in RFC 5424 with its original timestamp."""
    timestamp = parse_mikrotik_timestamp(message, timezone_name)
    return f"1 {timestamp.isoformat(timespec='seconds')} - logs_ingest - - - {message}"


def ship_logs(
    source_files: list[Path],
    shipper_logger: logging.Logger,
    max_lines: int | None,
    dry_run: bool,
    timezone_name: str = DEFAULT_TIMEZONE,
) -> int:
    """Ship non-empty lines from files as syslog messages."""
    shipped_count = 0
    for source_file in source_files:
        LOGGER.info("Reading %s", source_file)
        with source_file.open("r", encoding="utf-8") as file_obj:
            for line_number, raw_line in enumerate(file_obj, start=1):
                message = raw_line.rstrip("\r\n")
                if not message:
                    continue

                if max_lines is not None and shipped_count >= max_lines:
                    return shipped_count

                if not dry_run:
                    try:
                        payload = format_rfc5424_message(message, timezone_name)
                    except ValueError as error:
                        raise ValueError(
                            f"{source_file}:{line_number}: {error}"
                        ) from error
                    shipper_logger.info(payload)

                shipped_count += 1
    return shipped_count


def main() -> int:
    """Run log shipping."""
    args = parse_arguments()
    configure_logging(args.log_level)

    source_files = build_source_file_list(args.logs_glob)
    shipper_logger = create_syslog_logger(args.alloy_host, args.alloy_port, args.protocol)
    shipped_count = ship_logs(
        source_files,
        shipper_logger,
        args.max_lines,
        args.dry_run,
        args.timezone,
    )

    LOGGER.info(
        "Processed %d lines from %d files (dry_run=%s).",
        shipped_count,
        len(source_files),
        args.dry_run,
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
