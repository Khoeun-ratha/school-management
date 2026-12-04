"""Vercel entry point: Vercel serves the FastAPI `app` defined here.

Settings come from environment variables (Vercel → Project → Settings → Environment Variables):
  DATABASE_URL      Postgres connection string (added by the Neon integration)
  EDU_SERVICE_KEY   secret shared with the C# web server (reads all live events)
  EDU_TZ            school time zone, e.g. Asia/Phnom_Penh
"""
import os

os.environ.setdefault("EDU_TZ", "Asia/Phnom_Penh")  # Vercel servers run in UTC
if not os.environ.get("DATABASE_URL"):
    # No database connected yet: a temporary SQLite file (wiped whenever Vercel restarts the function).
    # /health shows "database": "sqlite" until Neon is connected.
    os.environ.setdefault("EDU_DB", "/tmp/educonnect.db")

from app.main import create_app  # noqa: E402

app = create_app()
