from __future__ import annotations

import time
from collections.abc import Iterator
from datetime import UTC, datetime
from zoneinfo import ZoneInfo

import pytest
from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric import rsa
from fastapi.testclient import TestClient
from numer_identity.testing import (
    StaticKeySource,
    make_test_keypair,
    sign_token,
    valid_claims,
)

from app.config import AppEnvironment, AuthAdapter, Settings
from app.main import create_app

ALMATY = ZoneInfo("Asia/Almaty")

BASE_ENV: dict[str, object] = {
    "APP_ENV": AppEnvironment.test,
    "AUTH_ADAPTER": AuthAdapter.host,
    "DATABASE_PATH": ":memory:",
}

STUDENT_TOKEN = "student-token-value"
OPERATOR_TOKEN = "operator-token-value"


def settings(**overrides: object) -> Settings:
    return Settings.model_validate({**BASE_ENV, **overrides})


def almaty(day: int, hour: int, minute: int = 0) -> datetime:
    return datetime(2026, 9, day, hour, minute, tzinfo=ALMATY)


def slot(day: int, hour: int) -> str:
    return almaty(day, hour).astimezone(UTC).strftime("%Y-%m-%dT%H:%M:%S.000Z")


# sunday 20 september, inside the window that opens the week of the 21st
WINDOW_OPEN = almaty(20, 21, 15)


def development_env(**overrides: object) -> dict[str, object]:
    return {
        "AUTH_ADAPTER": AuthAdapter.development,
        "DEVELOPMENT_AUTH_TOKEN": STUDENT_TOKEN,
        "DEVELOPMENT_OPERATOR_AUTH_TOKEN": OPERATOR_TOKEN,
        "DEVELOPMENT_CLOCK": WINDOW_OPEN.isoformat(),
        **overrides,
    }


@pytest.fixture
def development_settings() -> Settings:
    return settings(**development_env())


def bearer(token: str) -> dict[str, str]:
    return {"Authorization": f"Bearer {token}"}


@pytest.fixture
def client(development_settings: Settings) -> Iterator[TestClient]:
    with TestClient(
        create_app(development_settings),
        raise_server_exceptions=False,
    ) as test_client:
        yield test_client


HOST_ISSUER = "https://host.example.edu"
HOST_AUDIENCE = "clavis"

# one key pair for the whole session, generating rsa material is not free
_signing_key = rsa.generate_private_key(public_exponent=65537, key_size=2048)
_other_key = rsa.generate_private_key(public_exponent=65537, key_size=2048)


def public_pem(key: rsa.RSAPrivateKey) -> str:
    return (
        key.public_key()
        .public_bytes(
            encoding=serialization.Encoding.PEM,
            format=serialization.PublicFormat.SubjectPublicKeyInfo,
        )
        .decode()
    )


@pytest.fixture
def host_signing_key() -> rsa.RSAPrivateKey:
    return _signing_key


@pytest.fixture
def host_foreign_key() -> rsa.RSAPrivateKey:
    return _other_key


@pytest.fixture
def host_settings() -> Settings:
    return settings(
        HOST_JWT_ISSUER=HOST_ISSUER,
        HOST_JWT_AUDIENCE=HOST_AUDIENCE,
        HOST_JWT_ALGORITHM="RS256",
        HOST_JWT_PUBLIC_KEY=public_pem(_signing_key),
    )


FIREBASE_PROJECT = "demo-project"
STUDENT_UID = "A" * 28
OTHER_UID = "B" * 28

_firebase_key, _firebase_public_key = make_test_keypair()


def firebase_env(**overrides: object) -> dict[str, object]:
    return {
        "AUTH_ADAPTER": AuthAdapter.firebase,
        "FIREBASE_PROJECT_ID": FIREBASE_PROJECT,
        "DEVELOPMENT_CLOCK": WINDOW_OPEN.isoformat(),
        **overrides,
    }


def firebase_keys() -> StaticKeySource:
    return StaticKeySource({"test": _firebase_public_key})


def firebase_claims(uid: str = STUDENT_UID, **overrides: object) -> dict[str, object]:
    return valid_claims(
        FIREBASE_PROJECT,
        uid,
        time.time(),
        **{"email": "student@nu.edu.kz", **overrides},
    )


def firebase_token(uid: str = STUDENT_UID, **overrides: object) -> str:
    return sign_token(firebase_claims(uid, **overrides), _firebase_key)
