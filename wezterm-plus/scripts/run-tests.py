#!/usr/bin/env python3
from __future__ import annotations

import os
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def main() -> int:
    loader = unittest.TestLoader()
    suite = unittest.TestSuite()
    suite.addTests(loader.discover(str(ROOT / "tests"), pattern="test_*.py"))
    suite.addTests(loader.discover(str(ROOT / "tests" / "integration"), pattern="test_*.py"))
    if os.name == "nt":
        suite.addTests(loader.discover(str(ROOT / "tests" / "windows"), pattern="test_*.py"))
    result = unittest.TextTestRunner(verbosity=2).run(suite)
    if os.environ.get("GITHUB_ACTIONS") == "true":
        # Annotations stay readable when the full job log is not.
        for test, trace in result.failures + result.errors:
            detail = trace[-3000:].replace("%", "%25").replace("\r", "%0D").replace("\n", "%0A")
            print(f"::error title={test.id()}::{detail}".encode("ascii", "backslashreplace").decode(), flush=True)
    return 0 if result.wasSuccessful() else 1


if __name__ == "__main__":
    sys.exit(main())
