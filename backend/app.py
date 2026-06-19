"""MUSE Flask application entry point."""
import os
from datetime import timedelta

from flask import Flask, jsonify
from flask_cors import CORS
from flask_jwt_extended import JWTManager
from dotenv import load_dotenv

from routes.auth import auth_bp
from routes.scanner import scanner_bp
from routes.evaluator import evaluator_bp
from routes.manager import manager_bp

load_dotenv()


def create_app() -> Flask:
    app = Flask(__name__)

    # ── JWT config ─────────────────────────────────────────────────────────
    app.config["JWT_SECRET_KEY"] = os.environ.get(
        "JWT_SECRET_KEY", "muse-jwt-secret-change-in-production"
    )
    app.config["JWT_ACCESS_TOKEN_EXPIRES"] = timedelta(hours=12)

    # ── Extensions ─────────────────────────────────────────────────────────
    CORS(app, resources={r"/api/*": {"origins": "*"}})
    JWTManager(app)

    # ── Blueprints ─────────────────────────────────────────────────────────
    app.register_blueprint(auth_bp)
    app.register_blueprint(scanner_bp)
    app.register_blueprint(evaluator_bp)
    app.register_blueprint(manager_bp)

    # ── Error handlers ─────────────────────────────────────────────────────
    @app.errorhandler(404)
    def not_found(_):
        return jsonify(message="Endpoint not found"), 404

    @app.errorhandler(405)
    def method_not_allowed(_):
        return jsonify(message="Method not allowed"), 405

    @app.errorhandler(500)
    def internal_error(e):
        return jsonify(message=f"Internal server error: {e}"), 500

    # ── Health check ───────────────────────────────────────────────────────
    @app.get("/api/health")
    def health():
        return jsonify(status="ok", service="MUSE Backend"), 200

    return app


if __name__ == "__main__":
    application = create_app()
    debug = os.environ.get("FLASK_DEBUG", "false").lower() == "true"
    port = int(os.environ.get("PORT", 5000))
    application.run(host="0.0.0.0", port=port, debug=debug)
