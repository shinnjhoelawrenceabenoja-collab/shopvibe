import asyncio
import hashlib
import os
import smtplib
from email.message import EmailMessage
from pathlib import Path

from dotenv import load_dotenv

load_dotenv()


def _send_smtp(to_email: str, code: str, purpose: str):
    message = EmailMessage()
    message["Subject"] = "ShopVibe verification code"
    message["From"] = os.getenv("SMTP_USER", "")
    message["To"] = to_email
    message.set_content(
        f"Your ShopVibe {purpose} verification code is {code}. "
        "It expires in a few minutes. If you did not request it, ignore this email."
    )
    message.add_alternative(
        f"<p>Your ShopVibe {purpose} verification code is "
        f"<strong>{code}</strong>.</p><p>It expires in a few minutes. "
        "If you did not request it, ignore this email.</p>",
        subtype="html",
    )
    with smtplib.SMTP(
        os.getenv("SMTP_HOST", "smtp.gmail.com"),
        int(os.getenv("SMTP_PORT", "587")),
        timeout=15,
    ) as smtp:
        smtp.starttls()
        smtp.login(os.environ["SMTP_USER"], os.environ["SMTP_PASSWORD"])
        smtp.send_message(message)


def _write_outbox(to_email: str, code: str, purpose: str):
    outbox = Path(__file__).resolve().parents[1] / "outbox"
    outbox.mkdir(parents=True, exist_ok=True)
    recipient_id = hashlib.sha256(to_email.lower().encode("utf-8")).hexdigest()[:16]
    filename = f"{purpose}-{recipient_id}-{code}.txt"
    (outbox / filename).write_text(
        f"To: {to_email}\nPurpose: {purpose}\nVerification code: {code}\n",
        encoding="utf-8",
    )


async def send_verification_email(to_email: str, code: str, purpose: str):
    smtp_user = os.getenv("SMTP_USER", "").strip()
    smtp_password = os.getenv("SMTP_PASSWORD", "").strip()
    if not smtp_user or not smtp_password:
        await asyncio.to_thread(_write_outbox, to_email, code, purpose)
        return

    last_error = None
    for attempt in range(3):
        try:
            await asyncio.to_thread(_send_smtp, to_email, code, purpose)
            return
        except (OSError, smtplib.SMTPException) as exc:
            last_error = exc
            if attempt < 2:
                await asyncio.sleep(0.5 * (attempt + 1))
    raise RuntimeError("Unable to deliver verification email after three attempts.") from last_error
