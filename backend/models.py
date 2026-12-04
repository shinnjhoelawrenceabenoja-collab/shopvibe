from sqlalchemy import (
    CheckConstraint,
    CHAR,
    Column,
    Date,
    DateTime,
    ForeignKey,
    Index,
    Integer,
    String,
    Text,
    UniqueConstraint,
    func,
)
from sqlalchemy.orm import relationship

from database import Base


class User(Base):
    __tablename__ = "users"
    __table_args__ = (
        CheckConstraint("id_number ~ '^[0-9]{4}-[0-9]{4}$'", name="ck_users_id_number_format"),
        CheckConstraint(
            "shopper_tier IN ('Regular Shopper', 'VIP Member', 'Wholesale Buyer')",
            name="ck_users_shopper_tier",
        ),
    )

    id = Column(Integer, primary_key=True)
    id_number = Column(String(9), nullable=False, unique=True)
    first_name = Column(String(100), nullable=False)
    middle_name = Column(String(100))
    family_name = Column(String(100), nullable=False)
    name_extension = Column(String(15))
    birthdate = Column(Date, nullable=False)
    mobile_number_encrypted = Column(Text, nullable=False)
    shopper_tier = Column(String(30), nullable=False)
    preferred_delivery_date = Column(Date, nullable=False)
    delivery_notes = Column(String(100))
    email = Column(String(100), nullable=False, unique=True)
    username = Column(String(30), nullable=False, unique=True)
    password_hash = Column(Text, nullable=False)
    email_verified_at = Column(DateTime(timezone=True))
    failed_login_attempts = Column(Integer, nullable=False, default=0, server_default="0")
    locked_until = Column(DateTime(timezone=True))
    created_at = Column(DateTime(timezone=True), nullable=False, server_default=func.now())

    address = relationship("UserAddress", back_populates="user", uselist=False, cascade="all, delete-orphan")
    security_answers = relationship("SecurityAnswer", back_populates="user", cascade="all, delete-orphan")
    otp_codes = relationship("OtpCode", back_populates="user", cascade="all, delete-orphan")
    activity = relationship("ActivityLog", back_populates="user")


class UserAddress(Base):
    __tablename__ = "user_addresses"
    __table_args__ = (CheckConstraint("zip_code ~ '^[0-9]{4}$'", name="ck_user_addresses_zip_code"),)

    id = Column(Integer, primary_key=True)
    user_id = Column(Integer, ForeignKey("users.id", ondelete="CASCADE"), nullable=False, unique=True)
    purok_street = Column(String(100), nullable=False)
    barangay = Column(String(100), nullable=False)
    municipality_city = Column(String(100), nullable=False)
    province = Column(String(100), nullable=False)
    country = Column(String(100), nullable=False)
    zip_code = Column(CHAR(4), nullable=False)

    user = relationship("User", back_populates="address")


class SecurityAnswer(Base):
    __tablename__ = "security_answers"
    __table_args__ = (
        CheckConstraint("question_index BETWEEN 0 AND 2", name="ck_security_answers_question_index"),
        UniqueConstraint("user_id", "question_index", name="uq_security_answers_user_question"),
    )

    id = Column(Integer, primary_key=True)
    user_id = Column(Integer, ForeignKey("users.id", ondelete="CASCADE"), nullable=False)
    question_index = Column(Integer, nullable=False)
    answer_hash = Column(Text, nullable=False)

    user = relationship("User", back_populates="security_answers")


class OtpCode(Base):
    __tablename__ = "otp_codes"
    __table_args__ = (
        CheckConstraint("purpose IN ('register', 'login', 'reset')", name="ck_otp_codes_purpose"),
        CheckConstraint("attempts BETWEEN 0 AND 3", name="ck_otp_codes_attempts"),
        Index("ix_otp_codes_target_purpose_created", "target", "purpose", "created_at"),
    )

    id = Column(Integer, primary_key=True)
    user_id = Column(Integer, ForeignKey("users.id", ondelete="CASCADE"))
    purpose = Column(String(20), nullable=False)
    target = Column(String(100), nullable=False)
    code_hash = Column(Text, nullable=False)
    expires_at = Column(DateTime(timezone=True), nullable=False)
    attempts = Column(Integer, nullable=False, default=0, server_default="0")
    used_at = Column(DateTime(timezone=True))
    created_at = Column(DateTime(timezone=True), nullable=False, server_default=func.now())

    user = relationship("User", back_populates="otp_codes")


class ActivityLog(Base):
    __tablename__ = "activity_log"
    __table_args__ = (
        CheckConstraint(
            "event_type IN ('REGISTERED', 'OTP_SENT', 'OTP_FAILED', 'ACCOUNT_VERIFIED', "
            "'LOGIN_FAILED', 'LOGIN_SUCCESS')",
            name="ck_activity_log_event_type",
        ),
        Index("ix_activity_log_user_created", "user_id", "created_at"),
    )

    id = Column(Integer, primary_key=True)
    user_id = Column(Integer, ForeignKey("users.id", ondelete="SET NULL"))
    event_type = Column(String(40), nullable=False)
    ip_address = Column(String(45))
    user_agent = Column(Text)
    details = Column(Text)
    created_at = Column(DateTime(timezone=True), nullable=False, server_default=func.now())

    user = relationship("User", back_populates="activity")
