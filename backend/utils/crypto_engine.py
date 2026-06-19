"""Fernet symmetric encryption engine for answer scripts."""
import os
import base64
from cryptography.fernet import Fernet
from cryptography.hazmat.primitives.kdf.pbkdf2 import PBKDF2HMAC
from cryptography.hazmat.primitives import hashes


def _get_fernet() -> Fernet:
    """Derive a Fernet key from the master secret stored in env."""
    secret = os.environ.get("ENCRYPTION_SECRET", "default-secret-change-me")
    salt = os.environ.get("ENCRYPTION_SALT", "muse-salt-2025").encode()
    kdf = PBKDF2HMAC(
        algorithm=hashes.SHA256(),
        length=32,
        salt=salt,
        iterations=480_000,
    )
    key = base64.urlsafe_b64encode(kdf.derive(secret.encode()))
    return Fernet(key)


def encrypt_bytes(data: bytes) -> bytes:
    """Encrypt raw bytes; returns encrypted bytes."""
    return _get_fernet().encrypt(data)


def decrypt_bytes(data: bytes) -> bytes:
    """Decrypt encrypted bytes; returns original bytes."""
    return _get_fernet().decrypt(data)
