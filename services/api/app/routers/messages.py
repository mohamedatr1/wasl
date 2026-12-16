"""Buyer <-> seller messaging (from order pages and store profiles)."""
from fastapi import APIRouter, Depends, Query, Request
from pydantic import BaseModel, Field
from sqlalchemy import func, or_, select
from sqlalchemy.orm import Session

from app.database import get_db
from app.deps import client_ip, get_current_user
from app.errors import AppError
from app.helpers import abs_url, audit, notify
from app.models import Conversation, Message, Order, SellerProfile, User
from app.services import now_utc

router = APIRouter(prefix="/api/v1", tags=["messages"])


class ConversationCreateIn(BaseModel):
    seller_id: int = None
    store_slug: str = None
    order_id: int = None
    body: str = Field(default="", max_length=2000)


class MessageCreateIn(BaseModel):
    body: str = Field(min_length=1, max_length=2000)


def _seller_user_id(db, sp):
    owner = db.get(User, sp.user_id) if sp else None
    return owner.id if owner else None


def conversation_out(db, conv, viewer, base_url=None):
    sp = db.get(SellerProfile, conv.seller_id)
    buyer = db.get(User, conv.buyer_id)
    order = db.get(Order, conv.order_id) if conv.order_id else None
    seller_side = bool(sp and viewer is not None and sp.user_id == viewer.id)
    last = db.scalar(
        select(Message).where(Message.conversation_id == conv.id).order_by(Message.created_at.desc())
    )
    unread = 0
    if viewer is not None:
        unread = db.scalar(
            select(func.count(Message.id)).where(
                Message.conversation_id == conv.id,
                Message.sender_id != viewer.id,
                Message.read_at.is_(None),
            )
        ) or 0
    return {
        "id": conv.id,
        "buyer_id": conv.buyer_id,
        "seller_id": conv.seller_id,
        "buyer_name": (buyer.full_name if buyer else "") or (buyer.email if buyer else ""),
        "store_name": sp.store_name if sp else "",
        "store_slug": sp.slug if sp else "",
        "seller_logo_url": abs_url(sp.logo_url, base_url) if sp else None,
        "order_id": conv.order_id,
        "order_number": order.order_number if order else None,
        "is_seller_side": seller_side,
        "unread_count": unread,
        "last_message": (
            {"body": last.body, "created_at": last.created_at.isoformat() if last.created_at else None,
             "sender_id": last.sender_id}
            if last else None
        ),
        "created_at": conv.created_at.isoformat() if conv.created_at else None,
        "updated_at": conv.updated_at.isoformat() if conv.updated_at else None,
    }


def message_out(m):
    return {
        "id": m.id,
        "conversation_id": m.conversation_id,
        "sender_id": m.sender_id,
        "body": m.body,
        "read_at": m.read_at.isoformat() if m.read_at else None,
        "created_at": m.created_at.isoformat() if m.created_at else None,
    }


def _resolve_seller(db, body: ConversationCreateIn):
    sp = None
    if body.seller_id:
        sp = db.get(SellerProfile, body.seller_id)
    elif body.store_slug:
        sp = db.scalar(select(SellerProfile).where(SellerProfile.slug == body.store_slug))
    if not sp:
        raise AppError(404, "seller_not_found", "Store not found")
    return sp


def _participant(db, conv, user):
    if user.role in ("admin", "super_admin"):
        return True
    if conv.buyer_id == user.id:
        return True
    sp = db.get(SellerProfile, conv.seller_id)
    return bool(sp and sp.user_id == user.id)


def _notify_other(db, conv, sender):
    sp = db.get(SellerProfile, conv.seller_id)
    if sender.id == conv.buyer_id:
        target = sp.user_id if sp else None
        title = "New message from a customer"
    else:
        target = conv.buyer_id
        title = "Seller replied to your message"
    if target:
        notify(db, target, title, body="", ntype="message",
               payload={"conversation_id": conv.id, "link": f"/messages/{conv.id}"})


@router.post("/conversations", status_code=201)
def create_conversation(body: ConversationCreateIn, request: Request, db: Session = Depends(get_db), user: User = Depends(get_current_user)):
    sp = _resolve_seller(db, body)
    if sp.user_id == user.id:
        raise AppError(400, "cannot_message_own_store", "You cannot message your own store")
    order = None
    if body.order_id:
        order = db.get(Order, body.order_id)
        if not order or order.user_id != user.id or order.seller_id != sp.id:
            raise AppError(403, "order_seller_mismatch", "Order does not belong to this store for your account")
    q = select(Conversation).where(
        Conversation.buyer_id == user.id, Conversation.seller_id == sp.id
    )
    q = q.where(Conversation.order_id.is_(None)) if body.order_id is None else q.where(Conversation.order_id == body.order_id)
    conv = db.scalar(q)
    if conv is None:
        conv = Conversation(buyer_id=user.id, seller_id=sp.id, order_id=body.order_id)
        db.add(conv)
        db.flush()
    if body.body and body.body.strip():
        msg = Message(conversation_id=conv.id, sender_id=user.id, body=body.body.strip())
        db.add(msg)
    else:
        msg = None
    conv.updated_at = now_utc()
    audit(db, user.id, "message.sent", "conversation", conv.id, {"first": True}, client_ip(request))
    _notify_other(db, conv, user)
    db.commit()
    db.refresh(conv)
    return {"conversation": conversation_out(db, conv, user, str(request.base_url)), "message": message_out(msg) if msg else None}


@router.get("/conversations")
def list_conversations(request: Request, db: Session = Depends(get_db), user: User = Depends(get_current_user), scope: str = Query(default=None)):
    if scope == "admin":
        if user.role not in ("admin", "super_admin"):
            raise AppError(403, "forbidden", "Admin scope required")
        q = select(Conversation)
    else:
        sp = db.scalar(select(SellerProfile).where(SellerProfile.user_id == user.id))
        conds = [Conversation.buyer_id == user.id]
        if sp:
            conds.append(Conversation.seller_id == sp.id)
        q = select(Conversation).where(or_(*conds))
    rows = db.scalars(q.order_by(Conversation.updated_at.desc()).limit(100)).all()
    return {"items": [conversation_out(db, c, user, str(request.base_url)) for c in rows]}


@router.get("/admin/conversations")
def admin_list_conversations(request: Request, db: Session = Depends(get_db), user: User = Depends(get_current_user)):
    if user.role not in ("admin", "super_admin"):
        raise AppError(403, "forbidden", "Admin role required")
    rows = db.scalars(select(Conversation).order_by(Conversation.updated_at.desc()).limit(100)).all()
    return {"items": [conversation_out(db, c, user, str(request.base_url)) for c in rows]}


@router.get("/conversations/{conversation_id}")
def get_conversation(conversation_id: int, request: Request, db: Session = Depends(get_db), user: User = Depends(get_current_user)):
    conv = db.get(Conversation, conversation_id)
    if not conv or not _participant(db, conv, user):
        raise AppError(404, "conversation_not_found", "Conversation not found")
    # mark counterpart messages read for the viewer
    for m in db.scalars(select(Message).where(
        Message.conversation_id == conv.id, Message.sender_id != user.id, Message.read_at.is_(None)
    )).all():
        m.read_at = now_utc()
    db.commit()
    msgs = db.scalars(
        select(Message).where(Message.conversation_id == conv.id).order_by(Message.created_at.asc()).limit(200)
    ).all()
    return {"conversation": conversation_out(db, conv, user, str(request.base_url)),
            "messages": [message_out(m) for m in msgs]}


@router.post("/conversations/{conversation_id}/messages", status_code=201)
def send_message(conversation_id: int, body: MessageCreateIn, request: Request, db: Session = Depends(get_db), user: User = Depends(get_current_user)):
    conv = db.get(Conversation, conversation_id)
    if not conv or not _participant(db, conv, user):
        raise AppError(404, "conversation_not_found", "Conversation not found")
    msg = Message(conversation_id=conv.id, sender_id=user.id, body=body.body.strip())
    db.add(msg)
    conv.updated_at = now_utc()
    audit(db, user.id, "message.sent", "conversation", conv.id, {"first": False}, client_ip(request))
    _notify_other(db, conv, user)
    db.commit()
    db.refresh(msg)
    return message_out(msg)


@router.post("/conversations/{conversation_id}/read")
def mark_conversation_read(conversation_id: int, db: Session = Depends(get_db), user: User = Depends(get_current_user)):
    conv = db.get(Conversation, conversation_id)
    if not conv or not _participant(db, conv, user):
        raise AppError(404, "conversation_not_found", "Conversation not found")
    for m in db.scalars(select(Message).where(
        Message.conversation_id == conv.id, Message.sender_id != user.id, Message.read_at.is_(None)
    )).all():
        m.read_at = now_utc()
    db.commit()
    return {"ok": True}
