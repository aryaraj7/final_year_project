"""
Seed script – creates the initial Manager account and sample subjects.

Usage:
    cd backend
    python ../database/seed.py

Requires the backend/.env file to be configured.
"""
import os
import sys
import bcrypt
from pathlib import Path

# Load .env from backend/
env_path = Path(__file__).parent.parent / "backend" / ".env"
if env_path.exists():
    from dotenv import load_dotenv
    load_dotenv(env_path)
else:
    print("[!] backend/.env not found. Set SUPABASE_URL and SUPABASE_SERVICE_KEY env vars manually.")

from supabase import create_client

SUPABASE_URL = os.environ.get("SUPABASE_URL")
SUPABASE_SERVICE_KEY = os.environ.get("SUPABASE_SERVICE_KEY")

if not SUPABASE_URL or not SUPABASE_SERVICE_KEY:
    print("[ERROR] SUPABASE_URL and SUPABASE_SERVICE_KEY must be set.")
    sys.exit(1)

sb = create_client(SUPABASE_URL, SUPABASE_SERVICE_KEY)

# ── Manager account ──────────────────────────────────────────────────────────

MANAGER_EMAIL = "admin@muse.edu"
MANAGER_PASSWORD = "Admin@1234"   # Change this after first login!

existing = sb.table("users").select("id").eq("email", MANAGER_EMAIL).execute()
if existing.data:
    print(f"[skip] Manager account already exists: {MANAGER_EMAIL}")
else:
    h = bcrypt.hashpw(MANAGER_PASSWORD.encode(), bcrypt.gensalt()).decode()
    sb.table("users").insert({
        "name": "System Administrator",
        "email": MANAGER_EMAIL,
        "password_hash": h,
        "role": "manager",
        "is_active": True,
    }).execute()
    print(f"[ok] Manager account created: {MANAGER_EMAIL} / {MANAGER_PASSWORD}")
    print("     IMPORTANT: Change the password immediately after first login!")

# ── Sample subjects ──────────────────────────────────────────────────────────

SUBJECTS = [
    {"code": "CS301", "name": "Data Structures & Algorithms", "max_marks": 100, "question_count": 10},
    {"code": "CS302", "name": "Database Management Systems",  "max_marks": 100, "question_count": 10},
    {"code": "CS303", "name": "Computer Networks",           "max_marks": 100, "question_count": 10},
    {"code": "CS304", "name": "Operating Systems",           "max_marks": 100, "question_count": 10},
    {"code": "CS305", "name": "Software Engineering",         "max_marks": 100, "question_count": 10},
]

for s in SUBJECTS:
    exists = sb.table("subjects").select("id").eq("code", s["code"]).execute()
    if exists.data:
        print(f"[skip] Subject already exists: {s['code']}")
    else:
        sb.table("subjects").insert(s).execute()
        print(f"[ok] Subject created: {s['code']} – {s['name']}")

print("\n✓ Seeding complete.")
