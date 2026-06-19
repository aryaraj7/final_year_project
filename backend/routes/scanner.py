"""Scanner routes – upload and digitise answer scripts."""
import uuid
import io
from datetime import datetime, timezone, timedelta

from flask import Blueprint, request, jsonify, send_file
from flask_jwt_extended import jwt_required, get_jwt_identity

from utils.supabase_client import get_client
from utils.crypto_engine import encrypt_bytes
from utils.pdf_handler import split_pdf

scanner_bp = Blueprint("scanner", __name__, url_prefix="/api/scanner")

DAILY_UPLOAD_LIMIT = 30
STORAGE_BUCKET = "scripts"


def _require_role(allowed: list[str]):
    """Return the user dict if role is in allowed, else abort."""
    user_id = get_jwt_identity()
    sb = get_client()
    result = sb.table("users").select("*").eq("id", user_id).single().execute()
    user = result.data
    if not user or user.get("role") not in allowed:
        return None, jsonify(message="Access denied"), 403
    return user, None, None


@scanner_bp.get("/stats")
@jwt_required()
def get_stats():
    user_id = get_jwt_identity()
    sb = get_client()

    # Scripts uploaded by this scanner in the rolling 24h window
    since = (datetime.now(timezone.utc) - timedelta(hours=24)).isoformat()
    today_result = (
        sb.table("scripts")
        .select("id", count="exact")
        .eq("uploaded_by", user_id)
        .gte("uploaded_at", since)
        .execute()
    )
    uploaded_today = today_result.count or 0

    total_result = (
        sb.table("scripts")
        .select("id", count="exact")
        .eq("uploaded_by", user_id)
        .execute()
    )
    total = total_result.count or 0

    return jsonify(
        uploaded_today=uploaded_today,
        remaining_limit=max(0, DAILY_UPLOAD_LIMIT - uploaded_today),
        total_uploaded=total,
    ), 200


@scanner_bp.post("/answer-key")
@jwt_required()
def save_answer_key():
    """Save/replace the answer key + per-question marks for a subject."""
    user, err, code = _require_role(["scanner", "manager"])
    if err:
        return err, code

    data = request.get_json(force=True)
    subject_code = (data.get("subject_code") or "").strip()
    answer_key = data.get("answer_key")

    if not subject_code:
        return jsonify(message="subject_code is required"), 400
    if not isinstance(answer_key, list):
        return jsonify(message="answer_key must be a list"), 400

    # Normalise each entry → {"q": int, "answer": str, "marks": number}
    cleaned = []
    total_marks = 0
    for i, item in enumerate(answer_key, start=1):
        marks = item.get("marks") or 0
        try:
            marks = float(marks)
        except (TypeError, ValueError):
            marks = 0
        total_marks += marks
        cleaned.append(
            {
                "q": int(item.get("q") or i),
                "answer": str(item.get("answer") or "").strip(),
                "marks": marks,
            }
        )

    sb = get_client()
    existing = sb.table("subjects").select("id").eq("code", subject_code).execute()
    if not existing.data:
        return jsonify(message=f"Subject '{subject_code}' not found"), 404

    sb.table("subjects").update(
        {
            "answer_key": cleaned,
            "question_count": len(cleaned),
            "max_marks": int(total_marks),
        }
    ).eq("code", subject_code).execute()

    # Audit log
    now = datetime.now(timezone.utc).isoformat()
    sb.table("audit_logs").insert(
        {
            "action": "answer_key_updated",
            "user_id": user["id"],
            "details": f"Answer key for {subject_code}: {len(cleaned)} questions, {int(total_marks)} marks",
            "timestamp": now,
        }
    ).execute()

    return jsonify(
        message="Answer key saved",
        question_count=len(cleaned),
        total_marks=int(total_marks),
    ), 200


@scanner_bp.post("/upload")
@jwt_required()
def upload_script():
    user_id = get_jwt_identity()
    sb = get_client()

    # Verify role
    user_result = sb.table("users").select("role").eq("id", user_id).single().execute()
    user = user_result.data
    if not user or user.get("role") not in ("scanner", "manager"):
        return jsonify(message="Access denied"), 403

    # Check daily limit
    since = (datetime.now(timezone.utc) - timedelta(hours=24)).isoformat()
    count_result = (
        sb.table("scripts")
        .select("id", count="exact")
        .eq("uploaded_by", user_id)
        .gte("uploaded_at", since)
        .execute()
    )
    if (count_result.count or 0) >= DAILY_UPLOAD_LIMIT:
        return jsonify(message=f"Daily upload limit of {DAILY_UPLOAD_LIMIT} reached"), 429

    # Validate inputs
    barcode_id = request.form.get("barcode_id", "").strip()
    subject_code = request.form.get("subject_code", "").strip()
    if not barcode_id or not subject_code:
        return jsonify(message="barcode_id and subject_code are required"), 400

    # Check barcode uniqueness
    existing = (
        sb.table("scripts")
        .select("id")
        .eq("barcode_id", barcode_id)
        .execute()
    )
    if existing.data:
        return jsonify(message=f"Barcode '{barcode_id}' already uploaded"), 409

    # Read PDF bytes
    file = request.files.get("file")
    if not file:
        return jsonify(message="PDF file is required"), 400
    pdf_bytes = file.read()

    # Split PDF → identity (page 1) + content (pages 2+)
    identity_bytes, content_bytes = split_pdf(pdf_bytes)

    # Encrypt both parts
    encrypted_identity = encrypt_bytes(identity_bytes)
    encrypted_content = encrypt_bytes(content_bytes)

    # Generate masking UUID
    masking_id = str(uuid.uuid4())

    # Upload to Supabase Storage
    identity_path = f"identity/{masking_id}_identity.enc"
    content_path = f"content/{masking_id}_content.enc"

    sb.storage.from_(STORAGE_BUCKET).upload(
        identity_path,
        encrypted_identity,
        file_options={"content-type": "application/octet-stream"},
    )
    sb.storage.from_(STORAGE_BUCKET).upload(
        content_path,
        encrypted_content,
        file_options={"content-type": "application/octet-stream"},
    )

    # Get subject info
    subject_result = (
        sb.table("subjects").select("name").eq("code", subject_code).maybe_single().execute()
    )
    subject_name = subject_result.data["name"] if subject_result.data else subject_code

    # Store metadata in DB
    now = datetime.now(timezone.utc).isoformat()
    sb.table("scripts").insert(
        {
            "masking_id": masking_id,
            "barcode_id": barcode_id,
            "subject_code": subject_code,
            "subject_name": subject_name,
            "status": "unassigned",
            "identity_path": identity_path,
            "content_path": content_path,
            "uploaded_by": user_id,
            "uploaded_at": now,
        }
    ).execute()

    # Audit log
    sb.table("audit_logs").insert(
        {
            "action": "script_uploaded",
            "user_id": user_id,
            "details": f"Script {masking_id} uploaded for subject {subject_code}",
            "timestamp": now,
        }
    ).execute()

    return jsonify(
        message="Script uploaded and encrypted successfully",
        masking_id=masking_id,
    ), 201
