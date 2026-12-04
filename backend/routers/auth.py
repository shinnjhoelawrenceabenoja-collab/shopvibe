import os
from datetime import datetime, timedelta, timezone

from fastapi import APIRouter, BackgroundTasks, Depends, HTTPException, Request, status
from sqlalchemy import func, or_
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from database import get_db
from models import ActivityLog, OtpCode, SecurityAnswer, User, UserAddress
from schemas import (
    LoginRequest,
    RegisterRequest,
    ResendRequest,
    VerifyOtpRequest,
)
from services.auth_service import (
    create_tokens,
    encrypt_mobile_number,
    hash_password,
    lockout_seconds,
    verify_password,
)
from services.email_service import send_verification_email
from services.otp_service import hash_secret, issue_otp, resend_limits, verify_otp
from services.rules import OTP_EXPIRY_MINUTES

router = APIRouter(prefix="/auth", tags=["authentication"])


def _client_details(request: Request):
    return {
        "ip_address": request.client.host if request.client else None,
        "user_agent": request.headers.get("user-agent"),
    }


def _log(db: Session, request: Request, event_type: str, user_id=None, details=None):
    db.add(
        ActivityLog(
            user_id=user_id,
            event_type=event_type,
            details=details,
            **_client_details(request),
        )
    )


def _mask_email(email: str):
    local, separator, domain = email.partition("@")
    if not separator:
        return "***"
    visible = local[:1]
    return f"{visible}{'*' * max(2, len(local) - 1)}@{domain}"


def _dev_mode_without_smtp():
    return os.getenv("ENV", "development").lower() != "production" and (
        not os.getenv("SMTP_USER", "").strip() or not os.getenv("SMTP_PASSWORD", "").strip()
    )


def _dispatch_otp(background_tasks: BackgroundTasks, email: str, code: str, purpose: str):
    background_tasks.add_task(send_verification_email, email, code, purpose)
    return code if _dev_mode_without_smtp() else None


def _resolve_target_user(db: Session, target: str):
    return (
        db.query(User)
        .filter(or_(func.lower(User.email) == target.lower(), func.lower(User.username) == target.lower()))
        .with_for_update()
        .first()
    )


def _otp_target_for_verify(db: Session, purpose: str, target: str):
    if purpose == "register":
        return target.lower()
    user = _resolve_target_user(db, target)
    return user.email.lower() if user else target.lower()


def _verify_or_raise(db: Session, request: Request, purpose: str, target: str, code: str, user_id=None):
    valid, error_code, remaining = verify_otp(db, purpose, target, code)
    if not valid:
        otp = (
            db.query(OtpCode)
            .filter(OtpCode.purpose == purpose, OtpCode.target == target)
            .order_by(OtpCode.created_at.desc(), OtpCode.id.desc())
            .first()
        )
        _log(db, request, "OTP_FAILED", user_id or (otp.user_id if otp else None), error_code)
        db.commit()
        detail = {"code": error_code, "message": error_code.replace("_", " ").title()}
        if error_code == "OTP_INVALID":
            detail["remaining_attempts"] = remaining
        raise HTTPException(status_code=400, detail=detail)


@router.get("/check-username")
def check_username(username: str, db: Session = Depends(get_db)):
    existing = db.query(User.id).filter(func.lower(User.username) == username.lower()).first()
    available = existing is None
    return {
        "available": available,
        "message": "Username is available." if available else "Username is already taken.",
    }


@router.post("/register", status_code=status.HTTP_201_CREATED)
def register(
    payload: RegisterRequest,
    background_tasks: BackgroundTasks,
    request: Request,
    db: Session = Depends(get_db),
):
    today = datetime.now(timezone.utc).date()
    age = today.year - payload.birthdate.year - (
        (today.month, today.day) < (payload.birthdate.month, payload.birthdate.day)
    )
    if age < 18:
        raise HTTPException(status_code=422, detail="You must be at least 18 years old.")
    if not payload.privacy_consent:
        raise HTTPException(status_code=422, detail="RA 10173 privacy consent is required.")
    normalized_email = str(payload.email).lower()
    normalized_username = payload.username.strip().lower()
    if db.query(User.id).filter(
        or_(
            func.lower(User.email) == normalized_email,
            func.lower(User.username) == normalized_username.lower(),
            User.id_number == payload.id_number,
        )
    ).first():
        raise HTTPException(status_code=409, detail="An account with the supplied details already exists.")

    user = User(
        id_number=payload.id_number,
        first_name=payload.first_name.strip(),
        middle_name=payload.middle_name.strip() if payload.middle_name else None,
        family_name=payload.family_name.strip(),
        name_extension=payload.name_extension.strip() if payload.name_extension else None,
        birthdate=payload.birthdate,
        mobile_number_encrypted=encrypt_mobile_number(payload.mobile_number),
        shopper_tier=payload.shopper_tier,
        preferred_delivery_date=payload.preferred_delivery_date,
        delivery_notes=payload.delivery_notes,
        email=normalized_email,
        username=normalized_username,
        password_hash=hash_password(payload.password),
    )
    user.address = UserAddress(**payload.address.model_dump())
    user.security_answers = [
        SecurityAnswer(question_index=index, answer_hash=hash_secret(answer.strip().lower()))
        for index, answer in enumerate(payload.security_answers)
    ]
    db.add(user)
    try:
        db.flush()
        _, code = issue_otp(db, "register", normalized_email, user.id)
        _log(db, request, "REGISTERED", user.id)
        _log(db, request, "OTP_SENT", user.id)
        db.commit()
    except IntegrityError:
        db.rollback()
        raise HTTPException(status_code=409, detail="An account with the supplied details already exists.")

    dev_code = _dispatch_otp(background_tasks, normalized_email, code, "registration")
    response = {
        "verification_required": True,
        "masked_email": _mask_email(normalized_email),
        "expires_in_minutes": OTP_EXPIRY_MINUTES,
        "retry_after_seconds": 60,
    }
    if dev_code:
        response["dev_code"] = dev_code
    return response


@router.post("/register/verify")
def verify_registration(payload: VerifyOtpRequest, request: Request, db: Session = Depends(get_db)):
    target = payload.target.lower()
    user = db.query(User).filter(func.lower(User.email) == target).with_for_update().first()
    if user is None:
        raise HTTPException(status_code=400, detail={"code": "OTP_INVALID", "message": "OTP Invalid"})
    _verify_or_raise(db, request, "register", target, payload.code, user.id)
    user.email_verified_at = datetime.now(timezone.utc)
    _log(db, request, "ACCOUNT_VERIFIED", user.id)
    db.commit()
    return create_tokens(user.id, user.username)


@router.post("/login")
def login(
    payload: LoginRequest,
    background_tasks: BackgroundTasks,
    request: Request,
    db: Session = Depends(get_db),
):
    user = db.query(User).filter(func.lower(User.username) == payload.username.lower()).with_for_update().first()
    now = datetime.now(timezone.utc)
    if user is None:
        _log(db, request, "LOGIN_FAILED", details="Invalid credentials")
        db.commit()
        raise HTTPException(status_code=401, detail="Invalid username or password.")
    locked_until = user.locked_until
    if locked_until is not None:
        if locked_until.tzinfo is None:
            locked_until = locked_until.replace(tzinfo=timezone.utc)
        if locked_until > now:
            raise HTTPException(
                status_code=423,
                detail={
                    "code": "ACCOUNT_LOCKED",
                    "message": "Account temporarily locked.",
                    "retry_after_seconds": max(1, int((locked_until - now).total_seconds())),
                },
                headers={"Retry-After": str(max(1, int((locked_until - now).total_seconds())))},
            )
        user.locked_until = None

    if not verify_password(payload.password, user.password_hash):
        user.failed_login_attempts += 1
        seconds = lockout_seconds(user.failed_login_attempts)
        if seconds:
            user.locked_until = now + timedelta(seconds=seconds)
        _log(db, request, "LOGIN_FAILED", user.id, "Invalid credentials")
        db.commit()
        if seconds:
            raise HTTPException(
                status_code=423,
                detail={
                    "code": "ACCOUNT_LOCKED",
                    "message": "Account temporarily locked.",
                    "retry_after_seconds": seconds,
                },
                headers={"Retry-After": str(seconds)},
            )
        raise HTTPException(status_code=401, detail="Invalid username or password.")

    if user.email_verified_at is None:
        db.rollback()
        raise HTTPException(
            status_code=403,
            detail={"code": "EMAIL_NOT_VERIFIED", "message": "Email address has not been verified."},
        )
    _, code = issue_otp(db, "login", user.email.lower(), user.id)
    _log(db, request, "OTP_SENT", user.id)
    db.commit()
    dev_code = _dispatch_otp(background_tasks, user.email, code, "login")
    response = {
        "otp_required": True,
        "masked_email": _mask_email(user.email),
        "expires_in_minutes": OTP_EXPIRY_MINUTES,
        "retry_after_seconds": 60,
    }
    if dev_code:
        response["dev_code"] = dev_code
    return response


@router.post("/login/verify")
def verify_login(payload: VerifyOtpRequest, request: Request, db: Session = Depends(get_db)):
    target = _otp_target_for_verify(db, "login", payload.target)
    user = db.query(User).filter(func.lower(User.email) == target).with_for_update().first()
    if user is None:
        raise HTTPException(status_code=400, detail={"code": "OTP_INVALID", "message": "OTP Invalid"})
    _verify_or_raise(db, request, "login", target, payload.code, user.id)
    user.failed_login_attempts = 0
    user.locked_until = None
    _log(db, request, "LOGIN_SUCCESS", user.id)
    db.commit()
    return create_tokens(user.id, user.username)


@router.post("/resend")
def resend(
    payload: ResendRequest,
    background_tasks: BackgroundTasks,
    request: Request,
    db: Session = Depends(get_db),
):
    user = _resolve_target_user(db, payload.target)
    eligible = bool(
        user
        and (payload.purpose == "register" and user.email_verified_at is None
             or payload.purpose == "login" and user.email_verified_at is not None)
    )
    target = user.email.lower() if eligible else payload.target.lower()
    retry_after = resend_limits(db, payload.purpose, target)
    if retry_after:
        raise HTTPException(
            status_code=429,
            detail={"code": "RESEND_RATE_LIMITED", "message": "Please wait before requesting another code.",
                    "retry_after_seconds": retry_after},
            headers={"Retry-After": str(retry_after)},
        )
    if not eligible:
        return {
            "message": "If the account is eligible, a verification code has been sent.",
            "retry_after_seconds": 60,
            "expires_in_minutes": OTP_EXPIRY_MINUTES,
        }

    _, code = issue_otp(db, payload.purpose, target, user.id)
    _log(db, request, "OTP_SENT", user.id, "Resent OTP")
    db.commit()
    dev_code = _dispatch_otp(background_tasks, user.email, code, payload.purpose)
    response = {
        "message": "If the account is eligible, a verification code has been sent.",
        "retry_after_seconds": 60,
        "expires_in_minutes": OTP_EXPIRY_MINUTES,
    }
    if dev_code:
        response["dev_code"] = dev_code
    return response
