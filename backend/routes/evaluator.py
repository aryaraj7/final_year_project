"""Evaluator routes – blind grading of assigned scripts."""
import io
from datetime import datetime, timezone

from flask import Blueprint, request, jsonify, send_file
from flask_jwt_extended import jwt_required, get_jwt_identity

from utils.supabase_client import get_client
from utils.crypto_engine import decrypt_bytes

evaluator_bp = Blueprint("evaluator", __name__, url_prefix="/api/evaluator")

STORAGE_BUCKET = "scripts"


@evaluator_bp.get("/scripts")
@jwt_required()
def get_scripts():
    user_id = get_jwt_identity()
    sb = get_client()

    # Verify evaluator role
    user_result = sb.table("users").select("role").eq("id", user_id).single().execute()
    if not user_result.data or user_result.data["role"] != "evaluator":
        return jsonify(message="Access denied"), 403

    result = (
        sb.table("scripts")
        .select("*")
        .eq("evaluator_id", user_id)
        .order("uploaded_at", desc=True)
        .execute()
    )

    scripts = []
    for s in (result.data or []):
        scripts.append({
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
        })

    return jsonify(scripts=scripts), 200


@evaluator_bp.get("/script-pdf/<masking_id>")
@jwt_required()
def get_script_pdf(masking_id: str):
    """Decrypt and serve only the CONTENT portion of the script (anonymised)."""
    user_id = get_jwt_identity()
    sb = get_client()

    # Fetch script record – evaluator must own it
    result = (
        sb.table("scripts")
        .select("*")
        .eq("masking_id", masking_id)
        .single()
        .execute()
    )
    script = result.data
    if not script:
        return jsonify(message="Script not found"), 404

    user_result = sb.table("users").select("role").eq("id", user_id).single().execute()
    user_role = user_result.data["role"] if user_result.data else None

    if user_role == "evaluator" and script.get("evaluator_id") != user_id:
        return jsonify(message="Access denied"), 403

    if user_role not in ("evaluator", "manager"):
        return jsonify(message="Access denied"), 403

    # Download and decrypt the CONTENT file only (never the identity file)
    content_path = script["content_path"]
    encrypted_data = sb.storage.from_(STORAGE_BUCKET).download(content_path)
    pdf_bytes = decrypt_bytes(encrypted_data)

    return send_file(
        io.BytesIO(pdf_bytes),
        mimetype="application/pdf",
        download_name=f"{masking_id[:8]}.pdf",
    )


@evaluator_bp.post("/submit/<script_id>")
@jwt_required()
def submit_marks(script_id: str):
    user_id = get_jwt_identity()
    sb = get_client()

    # Verify evaluator role
    user_result = sb.table("users").select("role").eq("id", user_id).single().execute()
    if not user_result.data or user_result.data["role"] != "evaluator":
        return jsonify(message="Access denied"), 403

    # Fetch the script and confirm ownership
    result = sb.table("scripts").select("*").eq("id", script_id).single().execute()
    script = result.data
    if not script:
        return jsonify(message="Script not found"), 404
    if script.get("evaluator_id") != user_id:
        return jsonify(message="Script not assigned to you"), 403
    if script.get("status") == "evaluated":
        return jsonify(message="Script already evaluated and locked"), 409

    data = request.get_json(force=True)
    question_marks = data.get("question_marks", [])

    if not question_marks:
        return jsonify(message="question_marks list is required"), 400

    # Validate each entry: marks_obtained <= max_marks
    for qm in question_marks:
        obtained = qm.get("marks_obtained", 0)
        max_m = qm.get("max_marks", 0)
        if obtained < 0 or obtained > max_m:
            return jsonify(
                message=f"Q{qm.get('question_no')}: marks {obtained} exceeds max {max_m}"
            ), 400

    total = sum(qm.get("marks_obtained", 0) for qm in question_marks)
    now = datetime.now(timezone.utc).isoformat()

    sb.table("scripts").update(
        {
            "status": "evaluated",
            "question_marks": question_marks,
            "total_marks": total,
            "evaluated_at": now,
        }
    ).eq("id", script_id).execute()

    # Audit log
    sb.table("audit_logs").insert(
        {
            "action": "marks_submitted",
            "user_id": user_id,
            "details": f"Script {script['masking_id']} evaluated; total={total}",
            "timestamp": now,
        }
    ).execute()

    return jsonify(message="Marks submitted successfully", total_marks=total), 200
