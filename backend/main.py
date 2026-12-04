import os

from dotenv import load_dotenv
from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

load_dotenv()

if os.getenv("ENV", "development").lower() == "production":
    if not os.getenv("JWT_SECRET_KEY") or not os.getenv("AES_ENCRYPTION_KEY"):
        raise RuntimeError("JWT_SECRET_KEY and AES_ENCRYPTION_KEY must be configured in production.")

from routers.auth import router as auth_router

app = FastAPI(
    title="ShopVibe Authentication API",
    version="1.0.0",
    description="Secure registration, email OTP verification, and authentication for ShopVibe.",
)

app.add_middleware(
    CORSMiddleware,
    allow_origin_regex=r"^https?://(localhost|127\.0\.0\.1)(:\d+)?$",
    allow_credentials=True,
    allow_methods=["GET", "POST", "OPTIONS"],
    allow_headers=["*"],
)

app.include_router(auth_router)


@app.get("/health")
def health():
    return {"status": "ok"}
