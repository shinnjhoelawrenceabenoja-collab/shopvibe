import os

from dotenv import load_dotenv

load_dotenv()

D1 = int(os.getenv("D1", "4"))
D2 = int(os.getenv("D2", "7"))

MIN_USERNAME_LEN = 6 + (D1 % 3)
MAX_USERNAME_LEN = 16 + (D2 % 5)
MIN_PASSWORD_LEN = 8 + (D2 % 4)
MAX_PASSWORD_LEN = 72
MAX_NAME_LEN = 20 + D2
LOCKOUT_TIER_1 = 15 + D1
LOCKOUT_TIER_2 = 30 + (2 * D1)
LOCKOUT_TIER_3 = 60 + (4 * D1)
OTP_EXPIRY_MINUTES = 3 + (D2 % 3)
