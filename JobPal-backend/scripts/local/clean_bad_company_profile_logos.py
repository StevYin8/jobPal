#!/usr/bin/env python3
"""Clean cached profile fields that came from shared recruiting/campus domains."""
from __future__ import annotations

import argparse
from datetime import datetime
from pathlib import Path
import sys

from sqlalchemy.exc import SQLAlchemyError

APP_DIR = Path(__file__).resolve().parents[2]
if str(APP_DIR) not in sys.path:
    sys.path.insert(0, str(APP_DIR))

from scripts.local.scraper_dashboard import (  # noqa: E402
    CompanyProfile,
    _profile_description_is_rejected,
    _profile_logo_is_rejected,
    _profile_title_is_rejected,
    _with_db_retry,
)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--apply", action="store_true", help="Persist the cleanup. Default is dry-run.")
    parser.add_argument("--limit", type=int, default=0, help="Maximum rows to inspect; 0 means no limit.")
    args = parser.parse_args()

    inspected = 0
    matched: list[CompanyProfile] = []

    def _clean(db):
        nonlocal inspected
        query = (
            db.query(CompanyProfile)
            .order_by(CompanyProfile.company_id.asc())
        )
        if args.limit > 0:
            query = query.limit(args.limit)

        for profile in query.all():
            inspected += 1
            if (
                _profile_logo_is_rejected(profile)
                or _profile_title_is_rejected(profile.title, profile.company_name, profile.source_url or "")
                or _profile_description_is_rejected(profile.description, profile.company_name, profile.source_url or "")
            ):
                matched.append(profile)

        print(f"inspected={inspected} matched={len(matched)} apply={args.apply}")
        for profile in matched:
            bad_logo = _profile_logo_is_rejected(profile)
            bad_title = _profile_title_is_rejected(profile.title, profile.company_name, profile.source_url or "")
            bad_description = _profile_description_is_rejected(profile.description, profile.company_name, profile.source_url or "")
            print(
                f"{profile.company_id}\t{profile.company_name}\t"
                f"logo={bad_logo}\ttitle={bad_title}\tdescription={bad_description}\t"
                f"{profile.image_source or ''}\t{profile.source_url or ''}\t{profile.title or ''}\t{profile.image_url or ''}"
            )

        if not args.apply:
            print("dry-run only; rerun with --apply to clear these cached logos")
            return 0

        now = datetime.utcnow()
        for profile in matched:
            if _profile_logo_is_rejected(profile):
                profile.image_url = None
                profile.image_source = None
            if _profile_title_is_rejected(profile.title, profile.company_name, profile.source_url or ""):
                profile.title = profile.company_name
            if _profile_description_is_rejected(profile.description, profile.company_name, profile.source_url or ""):
                profile.description = None
            profile.error_message = "已清理疑似来自共享招聘/校园平台域名的平台画像缓存"
            profile.expires_at = now
        db.commit()
        print(f"cleared={len(matched)}")
        return len(matched)

    try:
        _with_db_retry(_clean)
    except (SQLAlchemyError, OSError, RuntimeError) as exc:
        print(f"database_error={exc}")
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
