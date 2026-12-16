import sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'services' / 'api'))
from sqlalchemy import select
from app.database import SessionLocal
from app.models import Address, Order, OrderItem, Payment, Refund, Shipment, ShipmentEvent

db = SessionLocal()
try:
    orders = db.scalars(select(Order)).all()
    smoke = [o for o in orders if (o.address_snapshot or {}).get('full_name') == 'Smoke Buyer']
    print('smoke orders:', len(smoke), [o.order_number for o in smoke])
    for o in smoke:
        for sh in db.scalars(select(Shipment).where(Shipment.order_id == o.id)).all():
            for ev in db.scalars(select(ShipmentEvent).where(ShipmentEvent.shipment_id == sh.id)).all():
                db.delete(ev)
            db.delete(sh)
        for p in db.scalars(select(Payment).where(Payment.order_id == o.id)).all():
            db.delete(p)
        for r in db.scalars(select(Refund).where(Refund.order_id == o.id)).all():
            db.delete(r)
        for it in db.scalars(select(OrderItem).where(OrderItem.order_id == o.id)).all():
            db.delete(it)
        db.delete(o)
    db.commit()
    addrs = db.scalars(select(Address).where(Address.full_name == 'Smoke Buyer')).all()
    for a in addrs:
        db.delete(a)
    db.commit()
    print('smoke addresses removed:', len(addrs))
finally:
    db.close()
