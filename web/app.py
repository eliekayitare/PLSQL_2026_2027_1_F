"""Rwanda Fire Safety Management System - Flask entry point."""
import logging
import secrets

from urllib.parse import urlencode

from flask import Flask, g, render_template, request, session

import db
from auth.csrf import init_csrf
from auth.routes import auth_bp
from config import Config
from core import cache, notify
from core.perms import can
from dashboard.routes import dashboard_bp
from modules.registry import nav_for_role
from modules.routes import modules_bp

logging.basicConfig(level=logging.INFO)


def create_app(config_overrides=None):
    app = Flask(__name__)
    app.config.from_object(Config)
    if config_overrides:
        app.config.update(config_overrides)

    key = app.config["SECRET_KEY"]
    if not key or key.startswith("CHANGE_ME"):
        if app.config["APP_ENV"] == "development":
            app.config["SECRET_KEY"] = secrets.token_hex(32)
            logging.warning("No SECRET_KEY set: using a temporary one (you will be signed out on restart).")
        else:
            raise RuntimeError("Set a real SECRET_KEY in .env")

    init_csrf(app)
    db.init_pool()  # safe: does nothing if Oracle settings are placeholders

    app.register_blueprint(auth_bp)
    app.register_blueprint(dashboard_bp)
    app.register_blueprint(modules_bp)

    @app.template_filter("num")
    def num(v):
        try:
            return f"{int(v):,}"
        except (TypeError, ValueError):
            return v

    def page_link(page):
        args = request.args.to_dict()
        args["page"] = page
        return request.path + "?" + urlencode(args)

    app.jinja_env.globals["page_link"] = page_link
    app.jinja_env.globals["can"] = can

    @app.context_processor
    def inject():
        user = getattr(g, "user", None)
        unread = None
        if user:
            unread = cache.get_or_load(f"unread:{user['user_id']}", 20, lambda: notify.unread_count(user["user_id"]))[0]
        return dict(
            nav=nav_for_role(user["role_key"]) if user else [],
            current_user=user,
            unread_count=unread,
            db_configured=db.is_configured(),
        )

    @app.after_request
    def headers(resp):
        resp.headers["X-Content-Type-Options"] = "nosniff"
        resp.headers["X-Frame-Options"] = "DENY"
        resp.headers["Referrer-Policy"] = "same-origin"
        resp.headers["Cache-Control"] = "no-store"
        return resp

    def _err(code, msg):
        def handler(e):
            return render_template("error.html", code=code, message=msg, active=""), code
        return handler

    for code, msg in ((400, "Bad request (the form may have expired - go back and try again)."),
                      (403, "You do not have permission to view this page."),
                      (404, "Page not found."), (500, "Something went wrong on the server.")):
        app.register_error_handler(code, _err(code, msg))

    @app.errorhandler(db.DatabaseUnavailable)
    def db_down(e):
        return render_template("error.html", code=503, message=str(e), active=""), 503

    return app


if __name__ == "__main__":
    application = create_app()
    application.run(debug=application.config["APP_ENV"] == "development")
