"""SIS5 demo app: a small Flask web service packed into a Docker image."""
import os
import socket
from datetime import datetime, timezone

from flask import Flask, jsonify

app = Flask(__name__)


@app.route("/")
def index():
    return (
        "<h1>SIS5 - Mariya Ovcharova</h1>"
        f"<p>Hello from container on host <b>{socket.gethostname()}</b></p>"
        f"<p>Role: {os.environ.get('APP_ROLE', 'unknown')}</p>"
    )


@app.route("/health")
def health():
    return jsonify(
        status="ok",
        host=socket.gethostname(),
        role=os.environ.get("APP_ROLE", "unknown"),
        time=datetime.now(timezone.utc).isoformat(),
    )


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=5000)
