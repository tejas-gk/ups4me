"""Unauthenticated public document routes. The token is the capability — anyone
holding the (unguessable) link can fetch the PDF, so NO auth dependency here."""

from __future__ import annotations

from fastapi import APIRouter, Depends
from fastapi.responses import Response
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.permissions import Perm
from app.db.session import get_db
from app.deps.auth import require_perm
from app.models.user import User
from app.services import document_service

router = APIRouter(tags=["public"])


@router.get("/d/{token}")
async def public_document(token: str, db: AsyncSession = Depends(get_db)):
    pdf, filename = await document_service.render(db, token)
    return Response(
        content=pdf,
        media_type="application/pdf",
        headers={
            "Content-Disposition": f'inline; filename="{filename}"',
            "X-Content-Type-Options": "nosniff",
        },
    )


@router.post("/documents/{token}/revoke")
async def revoke_document(
    token: str,
    actor: User = Depends(require_perm(Perm.INVOICE_MANAGE)),
    db: AsyncSession = Depends(get_db),
):
    await document_service.revoke(db, token)
    return {"message": "Document link revoked"}
