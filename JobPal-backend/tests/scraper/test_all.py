"""
Legacy manual scraper test aggregator.

This file used to import several environment-dependent scraper test modules.
For automated pytest runs we keep it collection-safe and non-executing, so the
CI/local full suite only covers stable tests.
"""

import pytest

pytestmark = pytest.mark.skip(
    reason="Legacy manual aggregator; excluded from automated pytest runs."
)


if __name__ == "__main__":
    print("Run specific scraper tests explicitly when needed.")
