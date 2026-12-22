"""Bounded Qt worker pools. Network requests never queue behind rendering or local saves."""
import logging
import threading

from PyQt6.QtCore import QRunnable, QThread, QThreadPool


def _pool(label, limit, priority):
    group = QThreadPool()
    group.setObjectName("BeyondOS-" + label)
    group.setMaxThreadCount(limit)
    group.setThreadPriority(priority)
    group.setExpiryTimeout(20000)
    return group


pools = {
    "disk": _pool("Disk", 2, QThread.Priority.NormalPriority),
    "save": _pool("Save", 1, QThread.Priority.NormalPriority),
    "video": _pool("Video", 2, QThread.Priority.LowPriority),
    "network": _pool("Network", 4, QThread.Priority.LowPriority),
    "compute": _pool("Compute", 1, QThread.Priority.LowPriority),
    "capture": _pool("Capture", 2, QThread.Priority.NormalPriority),
    # The multi-device socket is long-lived. Keep transfers ordered and never
    # let a large attachment block the weather, Wi-Fi or disk queues.
    "waSocket": _pool("WhatsAppSocket", 1, QThread.Priority.LowPriority),
    "waSend": _pool("WhatsAppSend", 1, QThread.Priority.LowPriority),
    "waTransfer": _pool("WhatsAppMedia", 2, QThread.Priority.LowPriority),
}


class Call(QRunnable):
    def __init__(self, function, args):
        super().__init__()
        self.function = function
        self.args = args
        self.finished = threading.Event()

    def run(self):
        try:
            self.function(*self.args)
        except Exception as exc:
            # Don't log filenames, credentials or user data.
            logging.error("Qt worker %s failed (%s)", self.function.__name__, type(exc).__name__)
        finally:
            self.finished.set()
            self.function = None
            self.args = ()

    def is_alive(self):
        return not self.finished.is_set()


def enqueue(function, *args, pool="disk", priority=0):
    job = Call(function, args)
    pools[pool].start(job, priority)
    return job


def drain():
    # Called after shutdown signals have stopped camera, inference and network sessions.
    for pool in pools.values():
        pool.waitForDone()
