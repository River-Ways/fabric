#!/usr/bin/env python3
"""Avenize-owned SMTP submission gateway. Python standard library only."""
from __future__ import annotations

import hashlib
import hmac
import json
import os
import re
import smtplib
import sqlite3
import ssl
import threading
import uuid
from email.message import EmailMessage
from email.utils import parseaddr
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from typing import Any

HOST = os.getenv("GATEWAY_HOST", "0.0.0.0")
PORT = int(os.getenv("GATEWAY_PORT", "8081"))
TOKEN = os.environ.get("AVENIZE_MAIL_GATEWAY_TOKEN", "")
SMTP_HOST = os.environ.get("STALWART_SMTP_HOST", "stalwart")
SMTP_PORT = int(os.getenv("STALWART_SMTP_PORT", "465"))
SMTP_USER = os.environ.get("STALWART_SMTP_USER", "")
SMTP_PASSWORD = os.environ.get("STALWART_SMTP_PASSWORD", "")
SMTP_FROM = os.environ.get("STALWART_DEFAULT_FROM", "notifications@avenize.test")
ALLOWED_DOMAINS = {
    item.strip().lower()
    for item in os.environ.get("AVENIZE_ALLOWED_FROM_DOMAINS", "avenize.test").split(",")
    if item.strip()
}
DB_PATH = os.environ.get("GATEWAY_DB_PATH", "/var/lib/avenize-mail-gateway/idempotency.sqlite3")
MAX_BODY_BYTES = 1_048_576
EMAIL_RE = re.compile(r"^[^@\s<>]+@[^@\s<>]+\.[^@\s<>]+$")


def connect_db() -> sqlite3.Connection:
    Path(DB_PATH).parent.mkdir(parents=True, exist_ok=True)
    db = sqlite3.connect(DB_PATH, timeout=10)
    db.execute("""
        CREATE TABLE IF NOT EXISTS submissions (
            idempotency_key TEXT PRIMARY KEY,
            message_id TEXT NOT NULL,
            payload_hash TEXT NOT NULL,
            state TEXT NOT NULL CHECK (state IN ('processing','accepted','uncertain','rejected')),
            smtp_response TEXT,
            created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
            updated_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
        )
    """)
    db.commit()
    return db


def valid_email(value: Any) -> bool:
    return isinstance(value, str) and len(value) <= 254 and EMAIL_RE.fullmatch(value) is not None


def sender_parts(value: Any) -> tuple[str, str]:
    if not isinstance(value, str):
        return "", ""
    display, address = parseaddr(value)
    return display, address


def canonical_payload(payload: dict[str, Any]) -> bytes:
    return json.dumps(payload, sort_keys=True, separators=(",", ":"), ensure_ascii=False).encode()


def smtp_submit(payload: dict[str, Any], message_id: str) -> str:
    sender = payload.get("from") or SMTP_FROM
    _, sender_address = sender_parts(sender)
    recipients = payload.get("to")
    if not valid_email(sender_address) or sender_address.rsplit("@", 1)[1].lower() not in ALLOWED_DOMAINS:
        raise ValueError("Sender domain is not authorized")
    if not isinstance(recipients, list) or len(recipients) != 1:
        raise ValueError("Exactly one recipient is required per message")
    if any(not valid_email(item) for item in recipients):
        raise ValueError("A recipient address is invalid")

    message = EmailMessage()
    message["From"] = sender
    message["To"] = ", ".join(recipients)
    message["Subject"] = str(payload.get("subject") or "")[:998]
    message["Message-ID"] = message_id
    message["X-Avenize-Message-ID"] = message_id
    text_body = payload.get("text") or ""
    html_body = payload.get("html") or ""
    if not isinstance(text_body, str) or not isinstance(html_body, str):
        raise ValueError("Message bodies must be strings")
    if len(text_body) + len(html_body) > 900_000:
        raise ValueError("Message content exceeds the size limit")
    message.set_content(text_body or "This message requires an HTML-capable email client.")
    if html_body:
        message.add_alternative(html_body, subtype="html")

    context = ssl.create_default_context()
    if SMTP_PORT == 465:
        client = smtplib.SMTP_SSL(SMTP_HOST, SMTP_PORT, timeout=15, context=context)
    else:
        client = smtplib.SMTP(SMTP_HOST, SMTP_PORT, timeout=15)
    try:
        client.ehlo()
        if SMTP_PORT != 465:
            client.starttls(context=context)
            client.ehlo()
        if SMTP_USER:
            client.login(SMTP_USER, SMTP_PASSWORD)
        refused = client.send_message(message, from_addr=sender_address, to_addrs=recipients)
        if refused:
            raise RuntimeError("SMTP server refused one or more recipients")
        return "250 message accepted by owned SMTP server"
    finally:
        try:
            client.quit()
        except Exception:
            client.close()


class Handler(BaseHTTPRequestHandler):
    server_version = "AvenizeMailGateway/1.0"

    def log_message(self, fmt: str, *args: Any) -> None:
        # Avoid logging message bodies, credentials, addresses or auth headers.
        print("mail-gateway " + (fmt % args).split("?", 1)[0])

    def respond(self, status: int, body: dict[str, Any]) -> None:
        raw = json.dumps(body).encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(raw)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(raw)

    def do_GET(self) -> None:
        if self.path == "/healthz":
            self.respond(200, {"ok": True, "service": "avenize-mail-gateway"})
            return
        if self.path.startswith("/v1/status/"):
            if not TOKEN or not hmac.compare_digest(
                self.headers.get("Authorization", ""), "Bearer " + TOKEN
            ):
                self.respond(401, {"error": "unauthorized"})
                return
            key = self.path.removeprefix("/v1/status/")
            try:
                uuid.UUID(key)
            except (ValueError, AttributeError):
                self.respond(400, {"error": "valid_idempotency_key_required"})
                return
            db = connect_db()
            try:
                row = db.execute(
                    "SELECT message_id,state FROM submissions WHERE idempotency_key=?",
                    (key,),
                ).fetchone()
            finally:
                db.close()
            if not row:
                self.respond(404, {"error": "submission_not_found"})
                return
            self.respond(200, {"status": row[1], "message_id": row[0]})
            return
        self.respond(404, {"error": "not_found"})

    def do_POST(self) -> None:
        if self.path != "/v1/send":
            self.respond(404, {"error": "not_found"})
            return
        if not TOKEN or not hmac.compare_digest(
            self.headers.get("Authorization", ""), "Bearer " + TOKEN
        ):
            self.respond(401, {"error": "unauthorized"})
            return
        try:
            length = int(self.headers.get("Content-Length", "0"))
        except ValueError:
            self.respond(400, {"error": "invalid_content_length"})
            return
        if length <= 0 or length > MAX_BODY_BYTES:
            self.respond(413, {"error": "payload_too_large_or_empty"})
            return
        try:
            payload = json.loads(self.rfile.read(length))
        except Exception:
            self.respond(400, {"error": "invalid_json"})
            return
        if not isinstance(payload, dict):
            self.respond(400, {"error": "invalid_payload"})
            return

        key = self.headers.get("Idempotency-Key", "")
        try:
            uuid.UUID(key)
        except (ValueError, AttributeError):
            self.respond(400, {"error": "valid_idempotency_key_required"})
            return

        try:
            # Validate before reserving the key.
            sender = payload.get("from") or SMTP_FROM
            _, sender_address = sender_parts(sender)
            if not valid_email(sender_address) or sender_address.rsplit("@", 1)[1].lower() not in ALLOWED_DOMAINS:
                raise ValueError("Sender domain is not authorized")
            recipients = payload.get("to")
            if not isinstance(recipients, list) or len(recipients) != 1 or any(not valid_email(x) for x in recipients):
                raise ValueError("Exactly one valid recipient is required per message")
            if not isinstance(payload.get("subject", ""), str) or not isinstance(payload.get("html", ""), str) or not isinstance(payload.get("text", ""), str):
                raise ValueError("subject, html and text must be strings")
            if len(payload.get("html", "")) + len(payload.get("text", "")) > 900_000:
                raise ValueError("Message content exceeds the size limit")
        except ValueError as error:
            self.respond(400, {"error": str(error)})
            return

        payload_hash = hashlib.sha256(canonical_payload(payload)).hexdigest()
        message_id = "<" + str(uuid.uuid5(uuid.NAMESPACE_URL, "avenize-mail:" + key)) + "@avenize>"
        db = connect_db()
        try:
            db.execute("BEGIN IMMEDIATE")
            row = db.execute(
                "SELECT message_id,payload_hash,state,smtp_response FROM submissions WHERE idempotency_key=?",
                (key,),
            ).fetchone()
            if row:
                db.commit()
                if row[1] != payload_hash:
                    self.respond(409, {"error": "idempotency_key_payload_mismatch"})
                elif row[2] == "accepted":
                    self.respond(200, {"status": "accepted", "message_id": row[0], "replayed": True})
                else:
                    self.respond(409, {"status": row[2], "message_id": row[0], "error": "submission_not_safe_to_retry"})
                return
            db.execute(
                "INSERT INTO submissions(idempotency_key,message_id,payload_hash,state) VALUES(?,?,?,'processing')",
                (key, message_id, payload_hash),
            )
            db.commit()
        finally:
            db.close()

        try:
            response = smtp_submit(payload, message_id)
        except Exception as error:
            # SMTP may have accepted DATA immediately before a network failure.
            # Mark uncertain and refuse automatic replay to prevent duplicates.
            db = connect_db()
            try:
                db.execute(
                    "UPDATE submissions SET state='uncertain',smtp_response=?,updated_at=CURRENT_TIMESTAMP WHERE idempotency_key=?",
                    (type(error).__name__, key),
                )
                db.commit()
            finally:
                db.close()
            self.respond(502, {"status": "uncertain", "message_id": message_id, "error": "smtp_outcome_uncertain_manual_reconciliation_required"})
            return

        db = connect_db()
        try:
            db.execute(
                "UPDATE submissions SET state='accepted',smtp_response=?,updated_at=CURRENT_TIMESTAMP WHERE idempotency_key=?",
                (response, key),
            )
            db.commit()
        finally:
            db.close()
        self.respond(202, {"status": "accepted", "message_id": message_id, "replayed": False})


if __name__ == "__main__":
    if not TOKEN:
        raise SystemExit("AVENIZE_MAIL_GATEWAY_TOKEN must be configured")
    ThreadingHTTPServer((HOST, PORT), Handler).serve_forever()
