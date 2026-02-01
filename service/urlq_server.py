#!/usr/bin/env python3
import subprocess
from urllib.parse import urlparse

from flask import Flask, jsonify, make_response, request

DEFAULT_HTTP_HOST = "127.0.0.1"
DEFAULT_HTTP_PORT = 17845
YTDLP_COMMAND = ["yt-dlp", "--cookies-from-browser", "firefox"]


def validate_url(url: str) -> bool:
    if not (url.startswith("http://") or url.startswith("https://")):
        return False
    parsed = urlparse(url)
    if not parsed.hostname:
        return False
    host = parsed.hostname.lower()
    return host == "youtube.com" or host.endswith(".youtube.com") or host == "youtu.be"


def run_ytdlp(url: str) -> bool:
    args = [*YTDLP_COMMAND, url]
    try:
        process = subprocess.Popen(args)
    except OSError as exc:
        print(f"yt-dlp failed ({exc}) url={url}", flush=True)
        return False
    print(f"yt-dlp started pid={process.pid} url={url}", flush=True)
    return True


def create_app() -> Flask:
    app = Flask(__name__)

    @app.after_request
    def add_no_store(response):  # type: ignore[override]
        response.headers["Cache-Control"] = "no-store"
        return response

    @app.route("/ingest", methods=["OPTIONS"])
    def ingest_options():
        print("OPTIONS /ingest 204", flush=True)
        return make_response("", 204)

    @app.route("/ingest", methods=["POST"])
    def ingest():
        payload = request.get_json(silent=True)
        if payload is None:
            print("POST /ingest 400 invalid_json", flush=True)
            return jsonify({"error": "invalid_json"}), 400
        if not isinstance(payload, dict):
            print("POST /ingest 400 invalid_payload", flush=True)
            return jsonify({"error": "invalid_payload"}), 400

        raw_url = str(payload.get("url", "")).strip()
        if not raw_url:
            print("POST /ingest 400 missing_url", flush=True)
            return jsonify({"error": "missing_url"}), 400
        if not validate_url(raw_url):
            print(f"POST /ingest 400 invalid_url url={raw_url}", flush=True)
            return jsonify({"error": "invalid_url"}), 400

        ok = run_ytdlp(raw_url)
        status = 200 if ok else 500
        print(f"POST /ingest {status} url={raw_url}", flush=True)
        if ok:
            return jsonify({"status": "ok"}), 200
        return jsonify({"error": "yt_dlp_failed"}), 500

    @app.errorhandler(404)
    def not_found(_):  # type: ignore[override]
        print(f"{request.method} {request.path} 404", flush=True)
        return jsonify({"error": "not_found"}), 404

    return app


def main() -> int:
    host = DEFAULT_HTTP_HOST
    port = DEFAULT_HTTP_PORT
    app = create_app()
    print(f"listening on http://{host}:{port}/ingest")
    app.run(host=host, port=port, debug=False, use_reloader=False)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
