from datetime import date
from typing import List, Literal, Optional

from pydantic import BaseModel, ConfigDict, EmailStr, Field, constr, field_validator


class AddressRequest(BaseModel):
    purok_street: constr(min_length=1, max_length=100)
    barangay: constr(min_length=1, max_length=100)
    municipality_city: constr(min_length=1, max_length=100)
    province: constr(min_length=1, max_length=100)
    country: constr(min_length=1, max_length=100)
    zip_code: constr(pattern=r"^\d{4}$")


class RegisterRequest(BaseModel):
    id_number: constr(pattern=r"^\d{4}-\d{4}$")
    first_name: constr(min_length=1, max_length=100)
    middle_name: Optional[constr(max_length=100)] = None
    family_name: constr(min_length=1, max_length=100)
    name_extension: Optional[constr(max_length=15)] = None
    birthdate: date
    mobile_number: constr(min_length=7, max_length=30)
    shopper_tier: Literal["Regular Shopper", "VIP Member", "Wholesale Buyer"]
    preferred_delivery_date: date
    delivery_notes: Optional[constr(max_length=100)] = None
    email: EmailStr
    username: constr(min_length=1, max_length=30)
    password: constr(min_length=1, max_length=72)
    address: AddressRequest
    security_answers: List[constr(min_length=1, max_length=72)] = Field(min_length=3, max_length=3)
    privacy_consent: bool

    @field_validator("username")
    @classmethod
    def validate_username_size(cls, value):
        from services.rules import MAX_USERNAME_LEN, MIN_USERNAME_LEN

        if not MIN_USERNAME_LEN <= len(value) <= MAX_USERNAME_LEN:
            raise ValueError(f"Username must be between {MIN_USERNAME_LEN} and {MAX_USERNAME_LEN} characters.")
        return value

    @field_validator("password")
    @classmethod
    def validate_password_size(cls, value):
        from services.rules import MAX_PASSWORD_LEN, MIN_PASSWORD_LEN

        if not MIN_PASSWORD_LEN <= len(value) <= MAX_PASSWORD_LEN:
            raise ValueError(f"Password must be between {MIN_PASSWORD_LEN} and {MAX_PASSWORD_LEN} characters.")
        if len(value.encode("utf-8")) > 72:
            raise ValueError("Password must not exceed 72 UTF-8 bytes.")
        return value

    @field_validator("security_answers")
    @classmethod
    def validate_answer_size(cls, values):
        if any(len(value.strip().lower().encode("utf-8")) > 72 for value in values):
            raise ValueError("Security answers must not exceed 72 UTF-8 bytes.")
        return values

    @field_validator("first_name", "middle_name", "family_name")
    @classmethod
    def validate_names(cls, value):
        from services.rules import MAX_NAME_LEN

        value = value.strip() if value is not None else value
        if value is not None and len(value) > MAX_NAME_LEN:
            raise ValueError(f"Names must not exceed {MAX_NAME_LEN} characters.")
        return value

    @field_validator("privacy_consent")
    @classmethod
    def require_consent(cls, value):
        if not value:
            raise ValueError("RA 10173 privacy consent is required.")
        return value


class VerifyOtpRequest(BaseModel):
    target: constr(min_length=1, max_length=100)
    code: constr(pattern=r"^\d{6}$")


class LoginRequest(BaseModel):
    username: constr(min_length=1, max_length=30)
    password: constr(min_length=1, max_length=72)


class ResendRequest(BaseModel):
    purpose: Literal["register", "login"]
    target: constr(min_length=1, max_length=100)


class OtpIssuedResponse(BaseModel):
    verification_required: Optional[bool] = None
    otp_required: Optional[bool] = None
    masked_email: str
    expires_in_minutes: int
    retry_after_seconds: int
    dev_code: Optional[str] = None


class TokenResponse(BaseModel):
    access_token: str
    refresh_token: str
    token_type: str = "bearer"


class UsernameAvailabilityResponse(BaseModel):
    available: bool
    message: str


class ResendResponse(BaseModel):
    message: str
    retry_after_seconds: int
    expires_in_minutes: int
    dev_code: Optional[str] = None


class ErrorResponse(BaseModel):
    model_config = ConfigDict(extra="allow")
    detail: str
