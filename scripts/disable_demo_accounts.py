"""Deactivate all seeded demo accounts (run BEFORE any shared deployment).

Default is dry-run (prints what would change). Pass --execute to apply:
sets is_active=False on every @wasl.dz demo account and revokes their
refresh sessions. Production accounts (real customers/sellers) are untouched
because matching is restricted to the known demo email list.
"""
import argparse
import sys

from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'services' / 'api'))

DEMO_EMAILS = [
    "customer@wasl.dz", "customer2@wasl.dz", "customer3@wasl.dz", "customer4@wasl.dz", "customer5@wasl.dz",
    "seller@wasl.dz", "seller2@wasl.dz", "seller3@wasl.dz", "seller4@wasl.dz", "seller5@wasl.dz",
    "seller6@wasl.dz", "seller7@wasl.dz", "seller8@wasl.dz", "seller9@wasl.dz", "seller10@wasl.dz",
    "admin@wasl.dz", "super_admin@wasl.dz",
]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--execute", action="store_true", help="apply changes (default: dry-run)")
    args = ap.parse_args()

    from sqlalchemy import select
    from app.database import SessionLocal
    from app.models import User, RefreshSession
    from app.services import now_utc

    db = SessionLocal()
    try:
        users = db.scalars(select(User).where(User.email.in_(DEMO_EMAILS))).all()
        print(f"demo accounts found: {len(users)}")
        for u in users:
            print(f"  {'would deactivate' if not args.execute else 'deactivating'}: {u.email} (role={u.role}, active={u.is_active})")
        if not args.execute:
            print("dry-run only — pass --execute to deactivate and revoke sessions")
            return
        for u in users:
            u.is_active = False
            for sess in db.scalars(select(RefreshSession).where(RefreshSession.user_id == u.id, RefreshSession.revoked_at.is_(None))).all():
                sess.revoked_at = now_utc()
        db.commit()
        print(f"deactivated {len(users)} demo accounts and revoked their sessions")
    finally:
        db.close()


if __name__ == "__main__":
    main()
