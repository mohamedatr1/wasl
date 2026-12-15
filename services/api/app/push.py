"""Push notifications via FCM HTTP v1.

Configured when FCM_ACCESS_TOKEN (+ FCM_PROJECT_ID) are set: static access
token is used as the OAuth bearer token for simplicity (no google-auth dep).
TODO(security/ops): exchange a service account (FCM_SERVICE_ACCOUNT_PATH)
for a short-lived access token via google-auth when that dependency is added;
until then a service-account path alone logs a warning and no-ops.

send_to_user never raises into the request path: unconfigured/failures are
logged as structured warnings and reported in the returned summary.
"""
import logging

import httpx
from sqlalchemy import select

from app.config import get_settings
from app.models import DeviceToken

logger = logging.getLogger("vorio.push")
FCM_BASE = "https://fcm.googleapis.com/v1"


class PushService:
    def __init__(self, access_token="", project_id="", transport=None):
        self.access_token = access_token or ""
        self.project_id = project_id or ""
        self.transport = transport

    @property
    def configured(self) -> bool:
        return bool(self.access_token and self.project_id)

    def send_to_user(self, db, user_id, title, body="", data=None) -> dict:
        try:
            devices = db.scalars(select(DeviceToken).where(DeviceToken.user_id == user_id)).all()
        except Exception as exc:  # e.g. table not migrated yet — never break the request
            logger.warning("push device lookup failed", extra={"context": {"user_id": user_id, "error": str(exc)}})
            return {"configured": self.configured, "sent": 0, "failed": 0, "devices": 0}
        if not self.configured:
            logger.warning(
                "push not configured — notification queued in-app only",
                extra={"context": {"user_id": user_id, "devices": len(devices), "title": title}},
            )
            return {"configured": False, "sent": 0, "failed": 0, "devices": len(devices)}
        if not devices:
            return {"configured": True, "sent": 0, "failed": 0, "devices": 0}
        url = f"{FCM_BASE}/projects/{self.project_id}/messages:send"
        headers = {"Authorization": f"Bearer {self.access_token}", "Content-Type": "application/json"}
        sent = failed = 0
        flat_data = {str(k): str(v) for k, v in (data or {}).items()}
        try:
            with httpx.Client(transport=self.transport, timeout=10) as client:
                for d in devices:
                    payload = {"message": {"token": d.token, "notification": {"title": title, "body": body or ""}, "data": flat_data}}
                    try:
                        resp = client.post(url, json=payload, headers=headers)
                        if 200 <= resp.status_code < 300:
                            sent += 1
                        else:
                            failed += 1
                            logger.warning("push send failed", extra={"context": {"user_id": user_id, "device_id": d.id, "status": resp.status_code}})
                    except Exception as exc:
                        failed += 1
                        logger.warning("push send error", extra={"context": {"user_id": user_id, "device_id": d.id, "error": str(exc)}})
        except Exception as exc:
            logger.warning("push dispatch failed", extra={"context": {"user_id": user_id, "error": str(exc)}})
            return {"configured": True, "sent": sent, "failed": failed, "devices": len(devices)}
        return {"configured": True, "sent": sent, "failed": failed, "devices": len(devices)}


def get_push_service() -> PushService:
    s = get_settings()
    if s.fcm_service_account_path and not s.fcm_access_token:
        logger.warning(
            "FCM service account configured but static-token exchange is not implemented yet (see TODO in app/push.py) — push no-ops",
            extra={"context": {"service_account_path": s.fcm_service_account_path}},
        )
    return PushService(access_token=s.fcm_access_token, project_id=s.fcm_project_id)


def send_to_user(db, user_id, title, body="", data=None) -> dict:
    """Module-level hook used by notification dispatch. Never raises."""
    try:
        return get_push_service().send_to_user(db, user_id, title, body=body, data=data)
    except Exception as exc:  # pragma: no cover - PushService already swallows, belt & braces
        logger.warning("push dispatch crashed (swallowed)", extra={"context": {"user_id": user_id, "error": str(exc)}})
        return {"configured": False, "sent": 0, "failed": 0, "devices": 0}
