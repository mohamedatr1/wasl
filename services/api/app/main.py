import json
import logging
import mimetypes
import time
import uuid
from contextlib import asynccontextmanager

from fastapi import FastAPI, Request
from fastapi.middleware.cors import CORSMiddleware
from sqlalchemy import text

from fastapi.staticfiles import StaticFiles

from app.config import get_settings, get_demo_assets_dir
from app.database import engine
from app.errors import AppError, app_error_handler, http_error_handler, validation_handler
from starlette.exceptions import HTTPException as StarletteHTTPException
from fastapi.exceptions import RequestValidationError

settings = get_settings()


class JsonFormatter(logging.Formatter):
    def format(self, record):
        payload = {"level": record.levelname, "logger": record.name, "message": record.getMessage(), "time": self.formatTime(record)}
        extra = getattr(record, "context", None)
        if extra:
            payload.update(extra)
        return json.dumps(payload, ensure_ascii=False)


logger = logging.getLogger("wasl")
handler = logging.StreamHandler()
handler.setFormatter(JsonFormatter())
logger.handlers = [handler]
logger.setLevel(logging.INFO)
logger.propagate = False

if settings.sentry_dsn:
    try:
        import sentry_sdk
        sentry_sdk.init(dsn=settings.sentry_dsn, environment=settings.app_env, traces_sample_rate=0.0)
        logger.info("sentry initialized", extra={"context": {"environment": settings.app_env}})
    except Exception as _exc:
        logger.warning("sentry init failed", extra={"context": {"error": str(_exc)}})

_METRICS = {"counts": {}, "started_at": time.time()}


@asynccontextmanager
async def lifespan(_app):
    yield


app = FastAPI(title="WASL API", version="1.0.0", description="Premium multi-vendor marketplace API. Money is integer minor units (DZD centimes). COD is default; sandbox payments are clearly flagged and never store card data.", lifespan=lifespan)

app.add_exception_handler(AppError, app_error_handler)
app.add_exception_handler(StarletteHTTPException, http_error_handler)
app.add_exception_handler(RequestValidationError, validation_handler)

if settings.rate_limit_enabled:
    from app.rate_limit import RateLimitMiddleware, build_limiter

    app.add_middleware(RateLimitMiddleware, limiter=build_limiter(settings), trusted_proxy_count=settings.trusted_proxy_count)

from app.rate_limit import BodySizeLimitMiddleware

app.add_middleware(BodySizeLimitMiddleware, max_bytes=1024 * 1024)

origins = [o.strip() for o in settings.cors_origins.split(",") if o.strip()] or ["*"]
# Browsers reject credentialed CORS with a wildcard origin: only allow
# credentials with explicit origins.
allow_credentials = origins != ["*"]
app.add_middleware(CORSMiddleware, allow_origins=origins, allow_credentials=allow_credentials, allow_methods=["GET", "POST", "PUT", "PATCH", "DELETE", "OPTIONS"], allow_headers=["*"])


@app.middleware("http")
async def request_middleware(request: Request, call_next):
    rid = request.headers.get("X-Request-ID") or uuid.uuid4().hex
    request.state.request_id = rid
    start = time.time()
    response = await call_next(request)
    response.headers["X-Request-ID"] = rid
    response.headers["X-Content-Type-Options"] = "nosniff"
    response.headers["Referrer-Policy"] = "no-referrer"
    response.headers["X-Frame-Options"] = "DENY"
    if (settings.public_base_url or "").lower().startswith("https://"):
        response.headers["Strict-Transport-Security"] = "max-age=31536000; includeSubDomains"
    if request.url.path.startswith("/api/v1/auth/"):
        response.headers["Cache-Control"] = "no-store"
    _mkey = (request.method, "/" + "/".join(request.url.path.strip("/").split("/")[:3]), response.status_code)
    _METRICS["counts"][_mkey] = _METRICS["counts"].get(_mkey, 0) + 1
    logger.info("request", extra={"context": {"request_id": rid, "method": request.method, "path": request.url.path, "status": response.status_code, "duration_ms": round((time.time() - start) * 1000, 2)}})
    return response


@app.get("/health", tags=["system"])
def health():
    return {"status": "ok", "service": "wasl-api", "currency": "DZD"}


@app.get("/ready", tags=["system"])
def ready():
    try:
        with engine.connect() as conn:
            conn.execute(text("SELECT 1"))
        return {"status": "ready", "database": "ok"}
    except Exception as exc:
        logger.warning("readiness check failed", extra={"context": {"error": str(exc)}})
        from fastapi.responses import JSONResponse
        return JSONResponse(status_code=503, content={"error": {"code": "not_ready", "message": "database unavailable"}})


@app.get("/metrics", tags=["system"])
def metrics(request: Request):
    if settings.metrics_token and request.headers.get("X-Metrics-Token") != settings.metrics_token:
        from fastapi.responses import JSONResponse
        return JSONResponse(status_code=401, content={"error": {"code": "unauthorized", "message": "Invalid metrics token"}})
    lines = [
        "# HELP wasl_http_requests_total HTTP requests by method, path prefix and status",
        "# TYPE wasl_http_requests_total counter",
    ]
    for (method, path, status), count in sorted(_METRICS["counts"].items()):
        lines.append(f'wasl_http_requests_total{{method="{method}",path="{path}",status="{status}"}} {count}')
    lines.append(f"wasl_uptime_seconds {int(time.time() - _METRICS['started_at'])}")
    from fastapi.responses import PlainTextResponse
    return PlainTextResponse("\n".join(lines) + "\n")


# routers last
from app.routers import auth, catalog, seller, cart_checkout, orders, misc, admin, payments, messages  # noqa: E402

app.include_router(auth.router)
app.include_router(catalog.router)
app.include_router(seller.router)
app.include_router(cart_checkout.router)
app.include_router(orders.router)
app.include_router(misc.router)
app.include_router(admin.router)
app.include_router(payments.router)
app.include_router(messages.router)

# Seed demo images: stored media URLs are relative (/assets/demo-images/...)
# and are served from the repo assets dir (DEMO_ASSETS_DIR override).
# Mount last so API routes take precedence; skip gracefully if absent.
# Windows' mimetype registry lacks webp/avif: register explicitly so StaticFiles
# serves image/webp instead of application/octet-stream.
mimetypes.add_type("image/webp", ".webp")
mimetypes.add_type("image/avif", ".avif")
_assets_dir = get_demo_assets_dir()
if _assets_dir.is_dir():
    app.mount("/assets", StaticFiles(directory=str(_assets_dir)), name="assets")
    logger.info("assets mounted", extra={"context": {"assets_dir": str(_assets_dir)}})
else:
    logger.warning("assets dir not found, /assets not mounted", extra={"context": {"assets_dir": str(_assets_dir)}})
