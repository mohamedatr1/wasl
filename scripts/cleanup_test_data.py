"""Remove E2E/smoke/security-check artifacts from the DEV database.

Targets only:
- users with emails e2e-*@wasl.dz or seccheck-*@wasl.dz (and their data)
- products with test SKUs/slugs (TEST-%, E2E-%, test-seller-product, e2e-seller-gadget)
- reviews / notifications containing 'E2E'
- 'Smoke Buyer' addresses and their orders (created by scripts/smoke_e2e.py)
Real demo data (seeded customers/sellers/orders) is untouched.
"""
import sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'services' / 'api'))

from sqlalchemy import select, or_
from app.database import SessionLocal
from app.models import (
    Address, AuditLog, Cart, CartItem, Conversation, Follow, Message, Notification,
    Order, OrderItem, Payment, Product, ProductMedia, ProductVariant, Refund,
    RefreshSession, Review, Shipment, ShipmentEvent, User, WishlistItem,
    PasswordResetToken,
)

db = SessionLocal()


def delete_order(o):
    for sh in db.scalars(select(Shipment).where(Shipment.order_id == o.id)).all():
        for ev in db.scalars(select(ShipmentEvent).where(ShipmentEvent.shipment_id == sh.id)).all():
            db.delete(ev)
        db.delete(sh)
    for r in db.scalars(select(Refund).where(Refund.order_id == o.id)).all():
        db.delete(r)
    db.flush()
    for p in db.scalars(select(Payment).where(Payment.order_id == o.id)).all():
        db.delete(p)
    for it in db.scalars(select(OrderItem).where(OrderItem.order_id == o.id)).all():
        db.delete(it)
    db.delete(o)


def delete_product(p):
    for it in db.scalars(select(OrderItem).where(OrderItem.product_id == p.id)).all():
        db.delete(it)
    for m in db.scalars(select(ProductMedia).where(ProductMedia.product_id == p.id)).all():
        db.delete(m)
    for v in db.scalars(select(ProductVariant).where(ProductVariant.product_id == p.id)).all():
        db.delete(v)
    db.delete(p)


try:
    users = db.scalars(select(User).where(or_(User.email.like('e2e-%@wasl.dz'), User.email.like('seccheck-%@wasl.dz'), User.email.like('diagfs-%@wasl.dz'), User.email.like('diag-%@wasl.dz')))).all()
    print('test users:', [u.email for u in users])
    for u in users:
        for fl in db.scalars(select(Follow).where(Follow.follower_id == u.id)).all():
            db.delete(fl)
        for conv in db.scalars(select(Conversation).where(Conversation.buyer_id == u.id)).all():
            for m in db.scalars(select(Message).where(Message.conversation_id == conv.id)).all():
                db.delete(m)
            db.delete(conv)
        for o in db.scalars(select(Order).where(Order.user_id == u.id)).all():
            delete_order(o)
        for rev in db.scalars(select(Review).where(Review.user_id == u.id)).all():
            db.delete(rev)
        for c in db.scalars(select(Cart).where(Cart.user_id == u.id)).all():
            for ci in db.scalars(select(CartItem).where(CartItem.cart_id == c.id)).all():
                db.delete(ci)
            db.delete(c)
        for a in db.scalars(select(Address).where(Address.user_id == u.id)).all():
            db.delete(a)
        for w in db.scalars(select(WishlistItem).where(WishlistItem.user_id == u.id)).all():
            db.delete(w)
        for n in db.scalars(select(Notification).where(Notification.user_id == u.id)).all():
            db.delete(n)
        for s in db.scalars(select(RefreshSession).where(RefreshSession.user_id == u.id)).all():
            db.delete(s)
        for t in db.scalars(select(PasswordResetToken).where(PasswordResetToken.user_id == u.id)).all():
            db.delete(t)
        db.execute(AuditLog.__table__.update().where(AuditLog.actor_id == u.id).values(actor_id=None))
        db.delete(u)
    db.commit()

    prods = db.scalars(select(Product).where(or_(
        Product.sku.like('TEST-%'), Product.sku.like('E2E-%'), Product.sku.like('DEEP-%'), Product.sku.like('UI-%'),
        Product.slug.in_(['test-seller-product', 'e2e-seller-gadget', 'deep-probe-gadget']),
    ))).all()
    print('test products:', [(p.id, p.slug) for p in prods])
    for p in prods:
        delete_product(p)
    db.commit()

    revs = db.scalars(select(Review).where(Review.body.like('%E2E%'))).all()
    for r in revs:
        db.delete(r)
    db.commit()
    print('e2e reviews deleted:', len(revs))

    notifs = db.scalars(select(Notification).where(or_(Notification.title.like('%E2E%'), Notification.body.like('%E2E%')))).all()
    for n in notifs:
        db.delete(n)
    db.commit()
    print('e2e notifications deleted:', len(notifs))

    smoke_addrs = db.scalars(select(Address).where(Address.full_name == 'Smoke Buyer')).all()
    # Orders store the address as a JSON snapshot (no address FK): match on it.
    smoke_orders = [o for o in db.scalars(select(Order)).all()
                    if (o.address_snapshot or {}).get('full_name') == 'Smoke Buyer']
    for o in smoke_orders:
        delete_order(o)
    db.commit()
    for a in smoke_addrs:
        db.delete(a)
    db.commit()
    print(f'smoke addresses removed: {len(smoke_addrs)}, their orders removed: {len(smoke_orders)}')

    from sqlalchemy import func
    print('users total:', db.scalar(select(func.count(User.id))))
    print('products total:', db.scalar(select(func.count(Product.id))))
finally:
    db.close()
