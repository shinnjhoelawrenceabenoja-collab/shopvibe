# ShopVibe authentication API

## Setup

1. Create a PostgreSQL database named `shopvibe`.
2. In pgAdmin's Query Tool, run [`schema.sql`](schema.sql) against that database.
3. Copy `.env.example` to `.env` and set `DATABASE_URL`, `JWT_SECRET_KEY`, and `AES_ENCRYPTION_KEY`.
4. Install dependencies and start the API from this directory:

   ```powershell
   python -m venv .venv
   .\.venv\Scripts\Activate.ps1
   pip install -r requirements.txt
   uvicorn main:app --reload
   ```

The API is available at `http://localhost:8000`; OpenAPI docs are at `/docs`.
When SMTP credentials are absent in development, messages are written to `outbox/`
and OTP endpoints include a `dev_code` for local testing. Do not enable this mode
in production.

## Registration payload

`POST /auth/register` expects identity and contact fields, `address` containing
`purok_street`, `barangay`, `municipality_city`, `province`, `country`, and
four-digit `zip_code`, exactly three `security_answers`, and
`privacy_consent: true`. `POST /auth/register/verify` accepts `target` (email)
and the six-digit `code`.

Login verification accepts the username or email used to log in as `target`.
Resend accepts `purpose` (`register` or `login`) and the account email/username.
