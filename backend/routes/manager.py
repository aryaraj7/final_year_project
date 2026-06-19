"""Manager routes – user management, allocation, stats, result export."""
import io
import csv
from datetime import datetime, timezone

import bcrypt
from flask import Blueprint, request, jsonify, send_file
from flask_jwt_extended import jwt_required, get_jwt_identity

from utils.supabase_client import get_client
from utils.crypto_engine import decrypt_bytes

manager_bp = Blueprint("manager", __name__, url_prefix="/api/manager")

STORAGE_BUCKET = "scripts"


def _require_manager():
    user_id = get_jwt_identity()
    sb = get_client()
    result = sb.table("users").select("role").eq("id", user_id).single().execute()
    user = result.data
    if not user or user.get("role") != "manager":
        return None, jsonify(message="Manager access required"), 403
    return user_id, None, None


# ─── Users ────────────────────────────────────────────────────────────────────

@manager_bp.get("/users")
@jwt_required()
def get_users():
    uid, err, code = _require_manager()
    if err:
        return err, code

    sb = get_client()
    result = sb.table("users").select(
        "id, name, email, role, subject_code, is_active, created_at"
    ).order("created_at", desc=True).execute()

    return jsonify(users=result.data or []), 200


@manager_bp.post("/users")
@jwt_required()
def create_user():
    uid, err, code = _require_manager()
    if err:
        return err, code

    data = request.get_json(force=True)
    name = (data.get("name") or "").strip()
    email = (data.get("email") or "").strip().lower()
    password = data.get("password") or ""
    role = data.get("role") or "scanner"
    subject_code = data.get("subject_code")

    if not name or not email or not password:
        return jsonify(message="name, email, and password are required"), 400
    if role not in ("scanner", "evaluator", "manager"):
        return jsonify(message="role must be scanner, evaluator, or manager"), 400
    if len(password) < 8:
        return jsonify(message="Password must be at least 8 characters"), 400

    sb = get_client()

    # Duplicate email check
    existing = sb.table("users").select("id").eq("email", email).execute()
    if existing.data:
        return jsonify(message="Email already registered"), 409

    password_hash = bcrypt.hashpw(password.encode(), bcrypt.gensalt()).decode()
    now = datetime.now(timezone.utc).isoformat()

    result = sb.table("users").insert(
        {
            "name": name,
            "email": email,
            "password_hash": password_hash,
            "role": role,
            "subject_code": subject_code,
            "is_active": True,
            "created_at": now,
        }
    ).execute()

    new_user = result.data[0] if result.data else {}

    # Audit log
    sb.table("audit_logs").insert(
        {
            "action": "user_created",
            "user_id": uid,
            "details": f"Created user {email} with role {role}",
            "timestamp": now,
        }
    ).execute()

    return jsonify(
        message="User created successfully",
        user={k: new_user.get(k) for k in ("id", "name", "email", "role")},
    ), 201


@manager_bp.patch("/users/<user_id>")
@jwt_required()
def toggle_user(user_id: str):
    uid, err, code = _require_manager()
    if err:
        return err, code

    data = request.get_json(force=True)
    is_active = data.get("is_active")
    if is_active is None:
        return jsonify(message="is_active field required"), 400

    sb = get_client()
    sb.table("users").update({"is_active": is_active}).eq("id", user_id).execute()

    action = "user_activated" if is_active else "user_deactivated"
    sb.table("audit_logs").insert(
        {
            "action": action,
            "user_id": uid,
            "details": f"User {user_id} set to is_active={is_active}",
            "timestamp": datetime.now(timezone.utc).isoformat(),
        }
    ).execute()

    return jsonify(message="User status updated"), 200


# ─── Subjects ─────────────────────────────────────────────────────────────────

@manager_bp.get("/subjects")
@jwt_required()
def get_subjects():
    # Accessible to all authenticated roles for subject lookup in scanner
    sb = get_client()
    result = sb.table("subjects").select("*").order("code").execute()
    return jsonify(subjects=result.data or []), 200


@manager_bp.post("/subjects")
@jwt_required()
def create_subject():
    uid, err, code = _require_manager()
    if err:
        return err, code

    data = request.get_json(force=True)
    subject_code = (data.get("code") or "").strip().upper()
    name = (data.get("name") or "").strip()
    max_marks = int(data.get("max_marks") or 100)
    question_count = int(data.get("question_count") or 10)
    answer_key = data.get("answer_key") or []

    if not subject_code or not name:
        return jsonify(message="code and name are required"), 400

    sb = get_client()
    existing = sb.table("subjects").select("id").eq("code", subject_code).execute()
    if existing.data:
        return jsonify(message="Subject code already exists"), 409

    result = sb.table("subjects").insert(
        {
            "code": subject_code,
            "name": name,
            "max_marks": max_marks,
            "question_count": question_count,
            "answer_key": answer_key,
        }
    ).execute()

    return jsonify(
        message="Subject created",
        subject=result.data[0] if result.data else {},
    ), 201


# ─── Scripts ──────────────────────────────────────────────────────────────────

@manager_bp.get("/scripts/unassigned")
@jwt_required()
def get_unassigned_scripts():
    uid, err, code = _require_manager()
    if err:
        return err, code

    sb = get_client()
    result = (
        sb.table("scripts")
        .select("*")
        .eq("status", "unassigned")
        .order("uploaded_at", desc=True)
        .execute()
    )
    return jsonify(scripts=_format_scripts(result.data or [])), 200


@manager_bp.get("/scripts")
@jwt_required()
def get_all_scripts():
    uid, err, code = _require_manager()
    if err:
        return err, code

    sb = get_client()
    result = (
        sb.table("scripts")
        .select("*, users!scripts_evaluator_id_fkey(name)")
        .order("uploaded_at", desc=True)
        .execute()
    )
    scripts = []
    for s in (result.data or []):
        fmt = _format_script(s)
        if s.get("users"):
            fmt["evaluator_name"] = s["users"].get("name")
        scripts.append(fmt)
    return jsonify(scripts=scripts), 200


@manager_bp.post("/allocate")
@jwt_required()
def allocate_scripts():
    uid, err, code = _require_manager()
    if err:
        return err, code

    data = request.get_json(force=True)
    script_ids = data.get("script_ids") or []
    evaluator_id = data.get("evaluator_id")

    if not script_ids or not evaluator_id:
        return jsonify(message="script_ids and evaluator_id are required"), 400

    sb = get_client()

    # Verify evaluator exists and is active
    ev = sb.table("users").select("name,role,is_active").eq("id", evaluator_id).single().execute()
    if not ev.data or ev.data.get("role") != "evaluator" or not ev.data.get("is_active"):
        return jsonify(message="Evaluator not found or inactive"), 404

    now = datetime.now(timezone.utc).isoformat()
    for sid in script_ids:
        sb.table("scripts").update(
            {"evaluator_id": evaluator_id, "status": "assigned", "assigned_at": now}
        ).eq("id", sid).eq("status", "unassigned").execute()

    sb.table("audit_logs").insert(
        {
            "action": "scripts_allocated",
            "user_id": uid,
            "details": f"{len(script_ids)} scripts allocated to {ev.data['name']}",
            "timestamp": now,
        }
    ).execute()

    return jsonify(message=f"{len(script_ids)} script(s) allocated successfully"), 200


# ─── Stats ────────────────────────────────────────────────────────────────────

@manager_bp.get("/stats")
@jwt_required()
def get_stats():
    uid, err, code = _require_manager()
    if err:
        return err, code

    sb = get_client()
    all_scripts = sb.table("scripts").select("status, evaluator_id, subject_code").execute()
    scripts = all_scripts.data or []

    total = len(scripts)
    unassigned = sum(1 for s in scripts if s["status"] == "unassigned")
    pending = sum(1 for s in scripts if s["status"] == "assigned")
    evaluated = sum(1 for s in scripts if s["status"] == "evaluated")

    # Per-evaluator progress
    evaluators_result = (
        sb.table("users")
        .select("id, name, subject_code")
        .eq("role", "evaluator")
        .eq("is_active", True)
        .execute()
    )
    evaluators_data = []
    for ev in (evaluators_result.data or []):
        ev_scripts = [s for s in scripts if s.get("evaluator_id") == ev["id"]]
        ev_evaluated = sum(1 for s in ev_scripts if s["status"] == "evaluated")
        evaluators_data.append(
            {
                "name": ev["name"],
                "subject": ev.get("subject_code", ""),
                "assigned": len(ev_scripts),
                "evaluated": ev_evaluated,
            }
        )

    return jsonify(
        total_scripts=total,
        unassigned=unassigned,
        pending=pending,
        evaluated=evaluated,
        evaluators=evaluators_data,
    ), 200


# ─── Results export ───────────────────────────────────────────────────────────

@manager_bp.get("/results")
@jwt_required()
def export_results():
    uid, err, code = _require_manager()
    if err:
        return err, code

    subject_code = request.args.get("subject_code", "").strip().upper()
    if not subject_code:
        return jsonify(message="subject_code query param required"), 400

    sb = get_client()
    scripts_result = (
        sb.table("scripts")
        .select("*")
        .eq("subject_code", subject_code)
        .eq("status", "evaluated")
        .execute()
    )
    scripts = scripts_result.data or []

    # Check all scripts for this subject are evaluated
    total_result = (
        sb.table("scripts").select("id", count="exact").eq("subject_code", subject_code).execute()
    )
    total_count = total_result.count or 0
    if len(scripts) < total_count:
        return jsonify(
            message=f"{total_count - len(scripts)} script(s) still pending evaluation"
        ), 400

    # De-anonymise: fetch identity PDFs to extract roll numbers
    # For now we use the identity storage path name as the Roll No placeholder
    rows = []
    for s in scripts:
        # Decrypt identity file to extract roll number (barcode_id is the canonical identifier)
        rows.append(
            {
                "Roll Number": s.get("barcode_id", s["masking_id"][:8].upper()),
                "Masking ID": s["masking_id"],
                "Subject Code": s["subject_code"],
                "Subject Name": s.get("subject_name", s["subject_code"]),
                "Total Marks": s.get("total_marks", 0),
                "Evaluated At": s.get("evaluated_at", ""),
            }
        )

    # Write CSV to memory
    buf = io.StringIO()
    writer = csv.DictWriter(buf, fieldnames=list(rows[0].keys()) if rows else [])
    writer.writeheader()
    writer.writerows(rows)
    csv_bytes = buf.getvalue().encode("utf-8-sig")

    # Audit log
    sb.table("audit_logs").insert(
        {
            "action": "results_exported",
            "user_id": uid,
            "details": f"Results exported for {subject_code} ({len(rows)} records)",
            "timestamp": datetime.now(timezone.utc).isoformat(),
        }
    ).execute()

    return send_file(
        io.BytesIO(csv_bytes),
        mimetype="text/csv",
        as_attachment=True,
        download_name=f"results_{subject_code}.csv",
    )


# ─── Helpers ──────────────────────────────────────────────────────────────────

def _format_script(s: dict) -> dict:
    return {
        "id": s["id"],
        "masking_id": s["masking_id"],
        "subject_code": s["subject_code"],
        "subject_name": s.get("subject_name", s["subject_code"]),
        "status": s["status"],
        "evaluator_id": s.get("evaluator_id"),
        "evaluator_name": None,
        "total_marks": s.get("total_marks"),
        "question_marks": s.get("question_marks", []),
        "uploaded_by": s["uploaded_by"],
        "uploaded_at": s["uploaded_at"],
        "evaluated_at": s.get("evaluated_at"),
    }


def _format_scripts(data: list) -> list:
    return [_format_script(s) for s in data]
