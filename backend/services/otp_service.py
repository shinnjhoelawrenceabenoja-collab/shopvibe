import secrets
from datetime import datetime, timedelta, timezone

from passlib.context import CryptContext
from sqlalchemy import func
from sqlalchemy.orm import Session

from models import OtpCode
from services.rules import OTP_EXPIRY_MINUTES

password_context = CryptContext(schemes=["bcrypt"], bcrypt__rounds=12, deprecated="auto")


def hash_secret(value: str) -> str:
    return password_context.hash(value)


def verify_secret(value: str, hashed: str) -> bool:
    return password_context.verify(value, hashed)


def issue_otp(db: Session, purpose: str, target: str, user_id=None):
    now = datetime.now(timezone.utc)
    (
        db.query(OtpCode)
        .filter(
            OtpCode.purpose == purpose,
            OtpCode.target == target,
            OtpCode.used_at.is_(None),
        )
        .update({OtpCode.used_at: now}, synchronize_session=False)
    )
    code = f"{secrets.randbelow(1_000_000):06d}"
    otp = OtpCode(
        user_id=user_id,
        purpose=purpose,
        target=target,
        code_hash=hash_secret(code),
        expires_at=now + timedelta(minutes=OTP_EXPIRY_MINUTES),
    )
    db.add(otp)
    db.flush()
    return otp, code


def verify_otp(db: Session, purpose: str, target: str, code: str):
    otp = (
        db.query(OtpCode)
        .filter(
            OtpCode.purpose == purpose,
            OtpCode.target == target,
            OtpCode.used_at.is_(None),
        )
        .order_by(OtpCode.created_at.desc(), OtpCode.id.desc())
        .with_for_update()
        .first()
    )
    if otp is None:
        latest = (
            db.query(OtpCode)
            .filter(OtpCode.purpose == purpose, OtpCode.target == target)
            .order_by(OtpCode.created_at.desc(), OtpCode.id.desc())
            .first()
        )
        if latest is not None and latest.attempts >= 3:
            return False, "OTP_CANCELLED", 0
        return False, "OTP_INVALID", 0

    now = datetime.now(timezone.utc)
    expiry = otp.expires_at
    if expiry.tzinfo is None:
        expiry = expiry.replace(tzinfo=timezone.utc)
    if expiry < now:
        otp.used_at = now
        return False, "OTP_EXPIRED", 0
    if otp.attempts >= 3:
        otp.used_at = now
        return False, "OTP_CANCELLED", 0
    if not verify_secret(code, otp.code_hash):
        otp.attempts += 1
        if otp.attempts >= 3:
            otp.used_at = now
        return False, "OTP_INVALID", max(0, 3 - otp.attempts)

    otp.used_at = now
    return True, "OTP_VERIFIED", 3 - otp.attempts


def resend_limits(db: Session, purpose: str, target: str):
    now = datetime.now(timezone.utc)
    latest = (
        db.query(OtpCode)
        .filter(OtpCode.purpose == purpose, OtpCode.target == target)
        .order_by(OtpCode.created_at.desc(), OtpCode.id.desc())
        .first()
    )
    if latest is None:
        return 0
    created = latest.created_at
    if created.tzinfo is None:
        created = created.replace(tzinfo=timezone.utc)
    age = (now - created).total_seconds()
    if age < 60:
        return max(1, int(60 - age))
    recent_count = (
        db.query(func.count(OtpCode.id))
        .filter(
            OtpCode.purpose == purpose,
            OtpCode.target == target,
            OtpCode.created_at >= now - timedelta(minutes=15),
        )
        .scalar()
    )
    if recent_count >= 4:
        oldest_recent = (
            db.query(OtpCode)
            .filter(
                OtpCode.purpose == purpose,
                OtpCode.target == target,
                OtpCode.created_at >= now - timedelta(minutes=15),
            )
            .order_by(OtpCode.created_at.asc())
            .first()
        )
        oldest_created = oldest_recent.created_at
        if oldest_created.tzinfo is None:
            oldest_created = oldest_created.replace(tzinfo=timezone.utc)
        return max(1, int((oldest_created + timedelta(minutes=15) - now).total_seconds()))
    return 0
