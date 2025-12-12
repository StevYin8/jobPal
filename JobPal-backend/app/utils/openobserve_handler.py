"""
OpenObserve log handler for loguru.
Sends logs to OpenObserve via HTTP API.
"""
import json
import queue
import threading
import time
from datetime import datetime
from typing import Optional

import requests


class OpenObserveHandler:
    """
    Loguru handler that sends logs to OpenObserve.
    Uses a background thread to batch and send logs asynchronously.
    """
    
    def __init__(
        self,
        url: str,
        org: str = "default",
        stream: str = "jobpal",
        username: str = "admin@jobpal.com",
        password: str = "JobPal2024!",
        batch_size: int = 10,
        flush_interval: float = 5.0,
    ):
        self.url = f"{url}/api/{org}/{stream}/_json"
        self.auth = (username, password)
        self.batch_size = batch_size
        self.flush_interval = flush_interval
        
        self._queue: queue.Queue = queue.Queue()
        self._stop_event = threading.Event()
        self._thread: Optional[threading.Thread] = None
        self._start_worker()
    
    def _start_worker(self):
        """Start the background worker thread."""
        self._thread = threading.Thread(target=self._worker, daemon=True)
        self._thread.start()
    
    def _worker(self):
        """Background worker that batches and sends logs."""
        batch = []
        last_flush = time.time()
        
        while not self._stop_event.is_set():
            try:
                # Try to get a log record with timeout
                try:
                    record = self._queue.get(timeout=1.0)
                    batch.append(record)
                except queue.Empty:
                    pass
                
                # Flush if batch is full or interval exceeded
                should_flush = (
                    len(batch) >= self.batch_size or
                    (batch and time.time() - last_flush >= self.flush_interval)
                )
                
                if should_flush:
                    self._send_batch(batch)
                    batch = []
                    last_flush = time.time()
                    
            except Exception as e:
                print(f"OpenObserve worker error: {e}")
    
    def _send_batch(self, batch: list):
        """Send a batch of logs to OpenObserve."""
        if not batch:
            return
        
        try:
            response = requests.post(
                self.url,
                auth=self.auth,
                json=batch,
                timeout=10,
                headers={"Content-Type": "application/json"}
            )
            if response.status_code != 200:
                print(f"OpenObserve error: {response.status_code} - {response.text}")
        except Exception as e:
            print(f"Failed to send logs to OpenObserve: {e}")
    
    def write(self, message):
        """Handle a log message from loguru."""
        record = message.record
        extra = record["extra"]
        
        log_entry = {
            "_timestamp": int(datetime.now().timestamp() * 1000000),  # microseconds
            "level": record["level"].name,
            "message": record["message"],
            "module": record["name"],
            "function": record["function"],
            "line": record["line"],
            "file": record["file"].name if record["file"] else "",
            "process": record["process"].name if record["process"] else "",
            "thread": record["thread"].name if record["thread"] else "",
            # 追踪字段
            "request_id": extra.get("request_id", "-"),
            "trace_id": extra.get("trace_id", "-"),
            "user_id": extra.get("user_id", "-"),
            "endpoint": extra.get("endpoint", "-"),
            "device_id": extra.get("device_id", "-"),
        }
        
        # Add exception info if present
        if record["exception"]:
            log_entry["exception"] = str(record["exception"])
            log_entry["exception_type"] = record["exception"].type.__name__ if record["exception"].type else ""
        
        self._queue.put(log_entry)
    
    def stop(self):
        """Stop the background worker."""
        self._stop_event.set()
        if self._thread:
            self._thread.join(timeout=5)


def create_openobserve_handler(
    url: str = "http://localhost:5080",
    org: str = "default", 
    stream: str = "jobpal",
    username: str = "admin@jobpal.com",
    password: str = "JobPal2024!",
):
    """Create an OpenObserve handler for loguru."""
    handler = OpenObserveHandler(
        url=url,
        org=org,
        stream=stream,
        username=username,
        password=password,
    )
    return handler.write
