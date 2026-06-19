"""Authentication routes."""
from flask import Blueprint, request, jsonify
from flask_jwt_extended import create_access_token, jwt_required, get_jwt_identity
import bcrypt

from utils.supabase_client import get_client

auth_bp = Blueprint("auth", __name__, url_prefix="/api/auth")


@auth_bp.post("/login")
def login():
    data = request.get_json(force=True)
    email = (data.get("email") or "").strip().lower()
    password = data.get("password") or ""

    if not email or not password:
        return jsonify(message="Email and password required"), 400

    sb = get_client()
    result = sb.table("users").select("*").eq("email", email).single().execute()

    user = result.data
    if not user:
        return jsonify(message="Invalid credentials"), 401

    if not user.get("is_active", True):
        return jsonify(message="Account is disabled. Contact your administrator."), 403

    stored_hash = user.get("password_hash", "")
    if not bcrypt.checkpw(password.encode(), stored_hash.encode()):
        return jsonify(message="Invalid credentials"), 401

    token = create_access_token(identity=user["id"])

    return jsonify(
        user={
            "id": user["id"],
            "name": user["name"],
            "email": user["email"],
            "role": user["role"],
            "subject_code": user.get("subject_code"),
            "is_active": user.get("is_active", True),
            "token": token,
        }
    ), 200


@auth_bp.post("/change-password")
@jwt_required()
def change_password():
    user_id = get_jwt_identity()
    data = request.get_json(force=True)
    current = data.get("current_password") or ""
    new_pwd = data.get("new_password") or ""

    if len(new_pwd) < 8:
        return jsonify(message="New password must be at least 8 characters"), 400

    sb = get_client()
    result = sb.table("users").select("password_hash").eq("id", user_id).single().execute()
    user = result.data
    if not user:
        return jsonify(message="User not found"), 404

    if not bcrypt.checkpw(current.encode(), user["password_hash"].encode()):
        return jsonify(message="Current password is incorrect"), 401

    new_hash = bcrypt.hashpw(new_pwd.encode(), bcrypt.gensalt()).decode()
    sb.table("users").update({"password_hash": new_hash}).eq("id", user_id).execute()

    return jsonify(message="Password updated successfully"), 200
