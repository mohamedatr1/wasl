"""In-process realtime event broker for messaging (SSE fan-out).

Works with sync FastAPI handlers (no event loop needed): each SSE connection
registers a thread-safe queue.Queue for the user; handlers publish JSON events
to every open queue of the participants. Single-instance only — for multi-worker
deployments swap this module for a Redis pub/sub backed implementation while
keeping the same subscribe/publish interface.
"""
from __future__ import annotations

import queue
import threading
from typing import Iterable


class Broker:
    def __init__(self, max_queue_size: int = 100):
        self._lock = threading.Lock()
        self._subs: dict[int, set[queue.Queue]] = {}
        self._max_queue_size = max_queue_size

    def subscribe(self, user_id: int) -> queue.Queue:
        q: queue.Queue = queue.Queue(maxsize=self._max_queue_size)
        with self._lock:
            self._subs.setdefault(int(user_id), set()).add(q)
        return q

    def unsubscribe(self, user_id: int, q: queue.Queue) -> None:
        with self._lock:
            users = self._subs.get(int(user_id))
            if users is not None:
                users.discard(q)
                if not users:
                    self._subs.pop(int(user_id), None)

    def publish(self, user_ids: Iterable[int], event: dict) -> int:
        """Deliver event to every queue of the given users. Returns delivered count.

        Slow consumers never block producers: when a queue is full, its oldest
        event is dropped to make room for the newest one (SSE also sends a
        full snapshot on reconnect via GET /conversations/{id}).
        """
        delivered = 0
        with self._lock:
            targets = [(uid, q) for uid in set(int(u) for u in user_ids) for q in self._subs.get(int(uid), ())]
        for _uid, q in targets:
            try:
                q.put_nowait(event)
            except queue.Full:
                try:
                    q.get_nowait()
                except queue.Empty:
                    pass
                try:
                    q.put_nowait(event)
                except queue.Full:
                    continue
            delivered += 1
        return delivered

    def subscriber_count(self, user_id: int | None = None) -> int:
        with self._lock:
            if user_id is None:
                return sum(len(v) for v in self._subs.values())
            return len(self._subs.get(int(user_id), ()))

    def reset(self) -> None:
        with self._lock:
            self._subs.clear()


broker = Broker()
