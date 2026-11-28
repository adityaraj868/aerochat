"""
    All the configuration set up for our chat app
"""
import os

# --- Constants ---
MAX_FREE_MESSAGES = 50
MAX_FREE_FILE_SIZE_MB = 2
MAX_FREE_FILE_SIZE_BYTES = MAX_FREE_FILE_SIZE_MB * 1024 * 1024
SECRET_KEY = os.environ.get("SECRET_KEY")
if not SECRET_KEY:
    raise RuntimeError("SECRET_KEY environment variable is required (generate one with: openssl rand -hex 32)")

# --- Public URL / cookie settings ---
# APP_BASE_URL is the public https URL users open, e.g. https://d1234abcd.cloudfront.net
# (no trailing slash). It is used to build the Cognito redirect URI so it is always
# correct behind CloudFront/ALB. Leave empty for local dev (falls back to request URL).
APP_BASE_URL = os.environ.get("APP_BASE_URL", "").rstrip("/")
# Must be true in production (HTTPS). Set COOKIE_SECURE=false ONLY for http://localhost.
COOKIE_SECURE = os.environ.get("COOKIE_SECURE", "true").lower() == "true"
COOKIE_SAMESITE = "none" if COOKIE_SECURE else "lax"

# --- AWS Service Names ---
DYNAMODB_WEBSOCKETS_USERS_TABLE = 'WebSocketUsers'
DYNAMODB_USERS_COGNITO_SESSIONS_TABLE = 'UserSessions'
DYNAMODB_CHATS_TABLE = 'ChatSessions'
DYNAMODB_MESSAGES_TABLE = "ChatMessages"
S3_BUCKET_NAME = os.environ.get("S3_BUCKET_NAME", "your-websocket-files-bucket")

# --- Cognito Config ---
COGNITO_USER_POOL_ID = os.environ.get("COGNITO_USER_POOL_ID")
COGNITO_REGION = os.environ.get("COGNITO_REGION")
COGNITO_APP_CLIENT_ID = os.environ.get("COGNITO_APP_CLIENT_ID")
COGNITO_APP_CLIENT_SECRET = os.environ.get("COGNITO_APP_CLIENT_SECRET") # Optional if you didn't set one
# The full domain prefix, e.g., "https://my-app.auth.us-east-1.amazoncognito.com"
COGNITO_DOMAIN = os.environ.get("COGNITO_DOMAIN") 
COGNITO_REDIRECT_URI = os.environ.get("COGNITO_REDIRECT_URI", "http://localhost:8000/chat")

if not all([COGNITO_USER_POOL_ID, COGNITO_REGION, COGNITO_APP_CLIENT_ID]):
    print("Warning: Cognito environment variables are not fully set. Auth will fail.")

COGNITO_JWKS_URL = f"https://cognito-idp.{COGNITO_REGION}.amazonaws.com/{COGNITO_USER_POOL_ID}/.well-known/jwks.json"
COGNITO_SIGNED_TOKEN = f"https://cognito-idp.{COGNITO_REGION}.amazonaws.com/{COGNITO_USER_POOL_ID}/.well-known/jwks.json"

# REDIS CONFIG
REDIS_CLUSTER_ENDPOINT = os.environ.get("REDIS_CLUSTER_ENDPOINT", "redis://localhost:6379")
