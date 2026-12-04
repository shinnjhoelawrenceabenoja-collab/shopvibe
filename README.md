# ShopVibe

ShopVibe is a Flutter Web registration and authentication portal backed by a
FastAPI and PostgreSQL API.

## Run the backend

Follow [`backend/README.md`](backend/README.md) to create the PostgreSQL schema,
configure `backend/.env`, install the Python requirements, and run the API at
`http://localhost:8000`.

## Run Flutter Web

Install Flutter 3.27+ and start the portal from the project root:

```powershell
flutter pub get
flutter run -d chrome
```

The web app calls `http://localhost:8000`. Keep the API running in a separate
terminal. For local OTP testing without SMTP credentials, the API writes
messages into `backend/outbox/` and includes a development code in the response.
Never use development OTP mode or placeholder secrets in production.

Run `flutter analyze`, `flutter test`, and `flutter build web --release` to
validate the frontend.
