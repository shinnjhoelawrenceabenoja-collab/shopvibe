CREATE TABLE users (
    id SERIAL PRIMARY KEY,
    id_number VARCHAR(9) NOT NULL UNIQUE,
    first_name VARCHAR(100) NOT NULL,
    middle_name VARCHAR(100),
    family_name VARCHAR(100) NOT NULL,
    name_extension VARCHAR(15),
    birthdate DATE NOT NULL,
    mobile_number_encrypted TEXT NOT NULL,
    shopper_tier VARCHAR(30) NOT NULL,
    preferred_delivery_date DATE NOT NULL,
    delivery_notes VARCHAR(100),
    email VARCHAR(100) NOT NULL UNIQUE,
    username VARCHAR(30) NOT NULL UNIQUE,
    password_hash TEXT NOT NULL,
    email_verified_at TIMESTAMPTZ,
    failed_login_attempts INT NOT NULL DEFAULT 0,
    locked_until TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT ck_users_id_number_format CHECK (id_number ~ '^[0-9]{4}-[0-9]{4}$'),
    CONSTRAINT ck_users_shopper_tier CHECK (
        shopper_tier IN ('Regular Shopper', 'VIP Member', 'Wholesale Buyer')
    )
);

CREATE TABLE user_addresses (
    id SERIAL PRIMARY KEY,
    user_id INT NOT NULL UNIQUE REFERENCES users(id) ON DELETE CASCADE,
    purok_street VARCHAR(100) NOT NULL,
    barangay VARCHAR(100) NOT NULL,
    municipality_city VARCHAR(100) NOT NULL,
    province VARCHAR(100) NOT NULL,
    country VARCHAR(100) NOT NULL,
    zip_code CHAR(4) NOT NULL CHECK (zip_code ~ '^[0-9]{4}$')
);

CREATE TABLE security_answers (
    id SERIAL PRIMARY KEY,
    user_id INT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    question_index INT NOT NULL CHECK (question_index BETWEEN 0 AND 2),
    answer_hash TEXT NOT NULL,
    CONSTRAINT uq_security_answers_user_question UNIQUE (user_id, question_index)
);

CREATE TABLE otp_codes (
    id SERIAL PRIMARY KEY,
    user_id INT REFERENCES users(id) ON DELETE CASCADE,
    purpose VARCHAR(20) NOT NULL,
    target VARCHAR(100) NOT NULL,
    code_hash TEXT NOT NULL,
    expires_at TIMESTAMPTZ NOT NULL,
    attempts INT NOT NULL DEFAULT 0,
    used_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT ck_otp_codes_purpose CHECK (purpose IN ('register', 'login', 'reset')),
    CONSTRAINT ck_otp_codes_attempts CHECK (attempts BETWEEN 0 AND 3)
);

CREATE TABLE activity_log (
    id SERIAL PRIMARY KEY,
    user_id INT REFERENCES users(id) ON DELETE SET NULL,
    event_type VARCHAR(40) NOT NULL,
    ip_address VARCHAR(45),
    user_agent TEXT,
    details TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT ck_activity_log_event_type CHECK (
        event_type IN (
            'REGISTERED', 'OTP_SENT', 'OTP_FAILED', 'ACCOUNT_VERIFIED',
            'LOGIN_FAILED', 'LOGIN_SUCCESS'
        )
    )
);

CREATE INDEX ix_otp_codes_target_purpose_created
    ON otp_codes (target, purpose, created_at DESC);
CREATE INDEX ix_otp_codes_active_lookup
    ON otp_codes (purpose, target, created_at DESC) WHERE used_at IS NULL;
CREATE INDEX ix_activity_log_user_created
    ON activity_log (user_id, created_at DESC);
