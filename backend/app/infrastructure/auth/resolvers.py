from __future__ import annotations

from collections.abc import Awaitable, Callable
from hmac import compare_digest
from typing import Any

import jwt
from numer_identity import (
    FirebaseVerifier,
    GoogleX509KeySource,
    KeySource,
    KeysUnavailable,
    TokenInvalid,
)

from app.config import AuthAdapter, Settings
from app.domain.auth import AccountStatus, ExternalIdentity, TokenIdentityResolver
from app.domain.errors import ServiceUnavailableError, UnauthorizedError


# rejects every token on purpose, replace it rather than fall back to development
class UnavailableHostPrincipalResolver:
    async def resolve(self, token: str) -> ExternalIdentity:
        raise UnauthorizedError(
            "host_auth_unconfigured",
            "The host authentication adapter is not configured.",
        )


# verifies what the host issued; it never mints, refreshes or stores a token
class HostPrincipalResolver:
    def __init__(self, settings: Settings) -> None:
        issuer = settings.host_jwt_issuer
        secret = settings.host_jwt_secret
        key = settings.host_jwt_public_key or (
            secret.get_secret_value() if secret is not None else None
        )
        audience = settings.host_jwt_audience
        if not issuer or not key or not audience:
            raise ValueError("host authentication is not configured")
        self._issuer = issuer
        self._key = key
        self._audience = audience
        self._algorithm = settings.host_jwt_algorithm.upper()
        self._subject_claim = settings.host_subject_claim
        self._operator_claim = settings.host_operator_claim
        self._operator_value = settings.host_operator_value

    async def resolve(self, token: str) -> ExternalIdentity:
        if not token:
            raise UnauthorizedError("token_missing", "Authentication is required.")

        try:
            claims = jwt.decode(
                token,
                self._key,
                algorithms=[self._algorithm],
                issuer=self._issuer,
                audience=self._audience,
                options={"require": ["exp", "iss", "aud"]},
            )
        except jwt.InvalidTokenError as error:
            raise UnauthorizedError(
                "token_invalid",
                "The authentication token is not valid.",
            ) from error

        return ExternalIdentity(
            external_issuer=self._issuer,
            external_subject=self._subject_of(claims),
            account_status=AccountStatus.active,
            is_operator=self._is_operator(claims),
        )

    def _subject_of(self, claims: dict[str, Any]) -> str:
        raw = claims.get(self._subject_claim)
        # a subject that is absent, blank or absurdly long identifies nobody
        subject = "" if raw is None else str(raw).strip()
        if not subject or len(subject) > 255:
            raise UnauthorizedError(
                "token_invalid",
                "The authentication token is not valid.",
            )
        return subject

    # a role is a claim the issuer made, never one the token holder asserts, and
    # it stays false unless the configured claim matches the configured value
    def _is_operator(self, claims: dict[str, Any]) -> bool:
        if not self._operator_claim or self._operator_value is None:
            return False
        value = claims.get(self._operator_claim)
        if value is None or isinstance(value, bool):
            return False
        return compare_digest(str(value), self._operator_value)


# config refuses to build this in production
class DevelopmentPrincipalResolver:
    def __init__(self, settings: Settings) -> None:
        student = settings.development_auth_token
        operator = settings.development_operator_auth_token
        if student is None or operator is None:
            raise ValueError("development authentication tokens are missing")
        self._student_token = student.get_secret_value()
        self._operator_token = operator.get_secret_value()
        self._student_subject = settings.development_auth_subject
        self._operator_subject = settings.development_operator_auth_subject

    async def resolve(self, token: str) -> ExternalIdentity:
        is_student = bool(token) and compare_digest(token, self._student_token)
        is_operator = bool(token) and compare_digest(token, self._operator_token)
        if not is_student and not is_operator:
            raise UnauthorizedError(
                "token_invalid",
                "The development authentication token is invalid.",
            )
        return ExternalIdentity(
            external_issuer="clavis-development",
            external_subject=(
                self._operator_subject if is_operator else self._student_subject
            ),
            account_status=AccountStatus.active,
            is_operator=is_operator,
        )


class FirebasePrincipalResolver:
    def __init__(
        self,
        verifier: FirebaseVerifier,
        *,
        operator_role: str,
        verified_email_domain: str,
    ) -> None:
        self._verifier = verifier
        self._operator_role = operator_role
        self._verified_suffix = f"@{verified_email_domain.lower()}"

    async def resolve(self, token: str) -> ExternalIdentity:
        try:
            claims = await self._verifier.verify(token)
        except TokenInvalid as error:
            raise UnauthorizedError(
                "token_invalid",
                "The authentication token is not valid.",
            ) from error
        except KeysUnavailable as error:
            raise ServiceUnavailableError(
                "identity_unavailable",
                "Sign-in cannot be verified right now.",
            ) from error
        if claims.email is None or not claims.email.lower().endswith(
            self._verified_suffix
        ):
            raise UnauthorizedError(
                "token_invalid",
                "A verified campus email is required.",
            )
        return ExternalIdentity(
            external_issuer=claims.issuer,
            external_subject=claims.uid,
            account_status=AccountStatus.active,
            display_name=claims.name,
            is_operator=self._operator_role in claims.roles,
        )


async def _nothing_to_close() -> None:
    return None


# a key source passed in belongs to the caller, only one built here is closed
def create_firebase_resolver(
    settings: Settings,
    key_source: KeySource | None = None,
) -> tuple[FirebasePrincipalResolver, Callable[[], Awaitable[None]]]:
    project_id = settings.firebase_project_id
    if not project_id:
        raise ValueError("firebase authentication is not configured")
    close: Callable[[], Awaitable[None]] = _nothing_to_close
    if key_source is None:
        google = GoogleX509KeySource()
        key_source, close = google, google.aclose
    verifier = FirebaseVerifier(
        project_id=project_id,
        key_source=key_source,
        roles_claim=settings.firebase_roles_claim,
    )
    resolver = FirebasePrincipalResolver(
        verifier,
        operator_role=settings.firebase_operator_role,
        verified_email_domain=settings.firebase_verified_email_domain,
    )
    return resolver, close


def create_principal_resolver(settings: Settings) -> TokenIdentityResolver:
    if settings.auth_adapter == AuthAdapter.firebase:
        raise ValueError("the firebase resolver needs create_firebase_resolver")
    if settings.auth_adapter == AuthAdapter.development:
        return DevelopmentPrincipalResolver(settings)
    if settings.host_auth_configured and settings.host_jwt_audience:
        return HostPrincipalResolver(settings)
    return UnavailableHostPrincipalResolver()
