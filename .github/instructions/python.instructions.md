---
description: This file describes the Python code style and best practices for text file processing in the project.
applyTo: **/*.py
---

# Clean Python Code Guide: Text File Processing

## General guidelines

- use context managers (`with` statement) for file operations to ensure proper resource management.
- while opening files ensure encoding is specified explicitly.
- use Type Hints and Docstrings for all functions and methods.
- while using list and dictionaries use type hints as `list` and `dict` respectively (small letters only).
- for constants use uppercase letters with underscores as separators (e.g., `MAX_RETRIES`), ensure type hints Final from `typing` module is used.
- use comprehensive error handling with try-except blocks.
- implement logging and status messages using `logging` module.
- use `pathlib` for file and directory manipulations.
- implement unit tests with minimal coverage of 90%.

## Additional recommendations

- follow PEP 8 style guide for code formatting.
- use virtual environments to manage project dependencies.
- keep functions small and focused on a single responsibility.
- prefer list comprehensions and generator expressions for concise and efficient code.
- avoid using wildcard imports (`from module import *`).
- document any third-party libraries used and their purpose.
- regularly run linters and formatters to maintain code quality.
- keep dependencies up-to-date and remove unused ones.
- write meaningful commit messages and maintain a clean Git history.

## Libraries preferences

- prefer using standard library modules whenever possible before considering third-party libraries, apart from exceptions listed below.
- for file parsing use pyparsing library, ensure proper grammar definitions and error handling.
- for http protocol interactions use `httpx` library, ensure proper error handling and timeouts are configured.
- for logging use the built-in `logging` module, configure appropriate log levels and formats.
- for testing use `unittest` or `pytest` frameworks, ensure comprehensive test coverage.
- for environment variable management use `python-dotenv` library to load variables from `.env` files.

## Python environment

- ensure Python 3.12 or higher is used for the project.
- use virtual environments to isolate project dependencies if anything needs to be installed.
- manage dependencies using `pip` and `pyproject.toml`, do not use `requirements.txt` file.
- avoid installing packages globally to prevent conflicts with system packages.
