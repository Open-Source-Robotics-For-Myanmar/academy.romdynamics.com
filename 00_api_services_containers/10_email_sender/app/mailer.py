"""SMTP delivery helpers for the academy email sender."""

from __future__ import annotations

import re
import smtplib
import ssl
from email.message import EmailMessage
from email.utils import formataddr, make_msgid
from typing import Any

EMAIL_RE = re.compile(r"^[^@\s]+@[^@\s]+\.[^@\s]+$")


def valid_email(value: str) -> bool:
    return bool(EMAIL_RE.fullmatch((value or "").strip()))


def is_configured(settings: dict[str, Any] | None) -> bool:
    if not settings:
        return False
    return bool(
        str(settings.get("host") or "").strip()
        and str(settings.get("username") or "").strip()
        and str(settings.get("password") or "")
        and valid_email(str(settings.get("from_email") or ""))
    )


def public_settings(settings: dict[str, Any] | None) -> dict[str, Any]:
    """Return the safe email settings shape (never expose the SMTP password)."""
    doc = settings or {}
    return {
        "configured": is_configured(doc),
        "host": str(doc.get("host") or ""),
        "port": int(doc.get("port") or 587),
        "security": str(doc.get("security") or "starttls"),
        "username": str(doc.get("username") or ""),
        "password_set": bool(doc.get("password")),
        "from_email": str(doc.get("from_email") or ""),
        "from_name": str(doc.get("from_name") or ""),
        "reply_to": str(doc.get("reply_to") or ""),
        "timeout_seconds": int(doc.get("timeout_seconds") or 15),
        "updated_at": (
            doc["updated_at"].isoformat() if doc.get("updated_at") else None
        ),
        "updated_by": doc.get("updated_by"),
    }


def build_message(
    settings: dict[str, Any],
    to: list[str],
    subject: str,
    text: str = "",
    html: str | None = None,
) -> EmailMessage:
    from_email = str(settings["from_email"]).strip()
    from_name = str(settings.get("from_name") or "").strip()
    message = EmailMessage()
    message["From"] = (
        formataddr((from_name, from_email)) if from_name else from_email
    )
    message["To"] = ", ".join(to)
    message["Subject"] = subject
    reply_to = str(settings.get("reply_to") or "").strip()
    if reply_to:
        message["Reply-To"] = reply_to
    message["Message-ID"] = make_msgid(domain=from_email.rsplit("@", 1)[-1])
    message.set_content(text or "")
    if html:
        message.add_alternative(html, subtype="html")
    return message


def send_email(
    settings: dict[str, Any],
    to: list[str],
    subject: str,
    text: str = "",
    html: str | None = None,
) -> dict[str, Any]:
    """Send one email through the configured SMTP server."""
    if not is_configured(settings):
        raise ValueError("Email sender is not configured.")
    host = str(settings["host"]).strip()
    port = int(settings.get("port") or 587)
    security = str(settings.get("security") or "starttls").lower()
    username = str(settings["username"]).strip()
    password = str(settings["password"])
    timeout = int(settings.get("timeout_seconds") or 15)
    from_email = str(settings["from_email"]).strip()
    message = build_message(settings, to, subject, text, html)

    context = ssl.create_default_context()
    server: smtplib.SMTP | smtplib.SMTP_SSL
    if security == "ssl":
        server = smtplib.SMTP_SSL(
            host, port, timeout=timeout, context=context
        )
    else:
        server = smtplib.SMTP(host, port, timeout=timeout)
        server.ehlo()
        if security == "starttls":
            server.starttls(context=context)
            server.ehlo()
    try:
        server.login(username, password)
        server.send_message(message, from_addr=from_email, to_addrs=to)
    finally:
        try:
            server.quit()
        except smtplib.SMTPException:
            pass

    return {
        "ok": True,
        "message_id": message["Message-ID"],
        "accepted": to,
    }
