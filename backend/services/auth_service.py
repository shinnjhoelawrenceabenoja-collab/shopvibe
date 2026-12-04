import base64
import hashlib
import os
from datetime import datetime, timedelta, timezone

from cryptography.hazmat.primitives.ciphers.aead import AESGCM
from dotenv import load_dotenv
from jose import jwt
from passlib.context import CryptContext

from services.rules import (
    LOCKOUT_TIER_1,
    LOCKOUT_TIER_2,
    LOCKOUT_TIER_3,
    MAX_NAME_LEN,
    MAX_PASSWORD_LEN,
    MAX_USERNAME_LEN,
    MIN_PASSWORD_LEN,
    MIN_USERNAME_LEN,
)

load_dotenv()

JWT_ALGORITHM = "HS256"
ACCESS_TOKEN_MINUTES = 15
REFRESH_TOKEN_DAYS = 7
password_context = CryptContext(schemes=["bcrypt"], bcrypt__rounds=12, deprecated="auto")


def hash_password(password: str) -> str:
    return password_context.hash(password)


def verify_password(password: str, password_hash: str) -> bool:
    return password_context.verify(password, password_hash)


def encrypt_mobile_number(number: str) -> str:
    raw_key = os.getenv("AES_ENCRYPTION_KEY", "shopvibe-development-key-change-me")
    key = hashlib.sha256(raw_key.encode("utf-8")).digest()
    nonce = os.urandom(12)
    encrypted = AESGCM(key).encrypt(nonce, number.encode("utf-8"), None)
    return base64.urlsafe_b64encode(nonce + encrypted).decode("ascii")


def create_tokens(user_id: int, username: str):
    secret = os.getenv("JWT_SECRET_KEY", "development-only-change-this-jwt-secret")
    now = datetime.now(timezone.utc)
    access = jwt.encode(
        {"sub": str(user_id), "username": username, "type": "access", "iat": now,
         "exp": now + timedelta(minutes=ACCESS_TOKEN_MINUTES)},
        secret,
        algorithm=JWT_ALGORITHM,
    )
    refresh = jwt.encode(
        {"sub": str(user_id), "username": username, "type": "refresh", "iat": now,
         "exp": now + timedelta(days=REFRESH_TOKEN_DAYS)},
        secret,
        algorithm=JWT_ALGORITHM,
    )
    return {"access_token": access, "refresh_token": refresh, "token_type": "bearer"}


def lockout_seconds(failed_attempts: int):
    if failed_attempts >= 9:
        return LOCKOUT_TIER_3
    if failed_attempts >= 6:
        return LOCKOUT_TIER_2
    if failed_attempts >= 3:
        return LOCKOUT_TIER_1
    return 0


__all__ = [
    "MAX_NAME_LEN",
    "MAX_PASSWORD_LEN",
    "MAX_USERNAME_LEN",
    "MIN_PASSWORD_LEN",
    "MIN_USERNAME_LEN",
    "create_tokens",
    "encrypt_mobile_number",
    "hash_password",
    "lockout_seconds",
    "verify_password",
]
