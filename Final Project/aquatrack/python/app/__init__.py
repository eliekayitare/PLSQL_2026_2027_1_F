"""Flask application factory, session security configuration, and global error handlers."""

from __future__ import annotations

import os
from pathlib import Path
import secrets
import sys
from typing import Any

from flask import Flask, render_template

AQUATRACK_ROOT = Path(__file__).resolve().parents[2]
if str(AQUATRACK_ROOT) not in sys.path:
    sys.path.insert(0, str(AQUATRACK_ROOT))

from python.app.blueprints.admin import admin_bp
from python.app.blueprints.ask import ask_bp
from python.app.blueprints.main import main_bp
from python.app.blueprints.requests_bp import requests_bp
from python.app.services import OracleService
from python.db import load_project_env


def create_app(service: Any | None = None, test_config: dict[str, Any] | None = None) -> Flask:
    """Create and configure the AquaTrack Flask application."""
    load_project_env()
    app = Flask(
        __name__,
        template_folder=str(Path(__file__).resolve().parent / "templates"),
        static_folder=str(Path(__file__).resolve().parent / "static"),
    )

    secret = os.getenv("APP_SECRET_KEY", "").strip()
    if not secret:
        secret = secrets.token_hex(32)

    app.config.update(
        SECRET_KEY=secret,
        SESSION_COOKIE_HTTPONLY=True,
        SESSION_COOKIE_SAMESITE="Lax",
        AQUATRACK_SERVICE=service or OracleService(),
    )
    if test_config:
        app.config.update(test_config)

    app.register_blueprint(main_bp)
    app.register_blueprint(requests_bp)
    app.register_blueprint(admin_bp)
    app.register_blueprint(ask_bp)

    @app.errorhandler(403)
    def handle_403(_err: Any) -> Any:
        return (
            render_template(
                "error.html",
                title="Access Restricted",
                message="You do not have permission to view this page.",
            ),
            403,
        )

    @app.errorhandler(404)
    def handle_404(_err: Any) -> Any:
        return (
            render_template(
                "error.html",
                title="Page Not Found",
                message="The requested page was not found.",
            ),
            404,
        )

    @app.errorhandler(500)
    def handle_500(_err: Any) -> Any:
        return (
            render_template(
                "error.html",
                title="Application Error",
                message="An unexpected error occurred. No database details are exposed.",
            ),
            500,
        )

    return app


app = create_app()
