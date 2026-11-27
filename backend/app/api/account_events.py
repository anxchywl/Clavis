from __future__ import annotations

import logging
import time

from fastapi import APIRouter, Request
from numer_identity import SignatureInvalid, verify_account_event

from app.application.booking_service import BookingService
from app.config import Settings
from app.domain.errors import ServiceUnavailableError, UnauthorizedError

# called by numer only, so it stays out of the published api description
router = APIRouter(include_in_schema=False)

FIREBASE_ISSUER_PREFIX = "https://securetoken.google.com/"

logger = logging.getLogger(__name__)


@router.post("/internal/v1/account-events", status_code=204)
async def account_events(request: Request) -> None:
    settings: Settings = request.app.state.settings
    secret = settings.account_events_secret
    if secret is None or not secret.get_secret_value():
        raise ServiceUnavailableError(
            "account_events_unconfigured",
            "Account events are not configured.",
        )
    try:
        event = verify_account_event(
            secret=secret.get_secret_value(),
            signature_header=request.headers.get("x-numer-signature"),
            raw_body=await request.body(),
            now=time.time(),
        )
    except SignatureInvalid as error:
        raise UnauthorizedError(
            "signature_invalid",
            "The signature is not valid.",
        ) from error

    service: BookingService = request.app.state.booking_service
    if event.type == "account.disabled":
        await service.acknowledge_event(event.id)
        return
    project_id = settings.firebase_project_id
    if not project_id or event.issuer != f"{FIREBASE_ISSUER_PREFIX}{project_id}":
        logger.warning("account deletion left pending for another issuer: %s", event.id)
        raise ServiceUnavailableError(
            "account_events_issuer_mismatch",
            "The account event issuer does not match this service.",
        )
    await service.forget_account(event_id=event.id, subject=event.subject)
