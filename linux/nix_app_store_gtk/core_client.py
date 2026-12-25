"""NDJSON RPC client for the shared headless Blood core (nix-app-store-core)."""

from __future__ import annotations

import json
import os
import shutil
import subprocess
import threading
from concurrent.futures import Future
from pathlib import Path
from typing import Any, Callable, Optional


class CoreError(Exception):
    """Raised when nix-app-store-core returns an error or disconnects."""


def resolve_core_binary() -> str:
    """Locate the sibling or PATH-installed nix-app-store-core executable."""
    env_override = os.environ.get("NIX_APP_STORE_CORE_BIN", "").strip()
    if env_override and os.access(env_override, os.X_OK):
        return env_override

    script_dir = Path(__file__).resolve().parent.parent
    candidates = [
        script_dir / "nix-app-store-core",
        script_dir.parent / "libexec" / "nix-app-store" / "nix-app-store-core",
        script_dir.parent / "bin" / "nix-app-store-core",
        script_dir.parent / "target" / "nix-app-store-core",
        script_dir.parent / "target" / "release" / "nix-app-store-core",
    ]
    for candidate in candidates:
        if candidate.is_file() and os.access(candidate, os.X_OK):
            return str(candidate)

    found = shutil.which("nix-app-store-core")
    if found:
        return found

    raise CoreError(
        "Could not find nix-app-store-core executable. "
        "Set NIX_APP_STORE_CORE_BIN or build the Blood core binary first."
    )


class CoreClient:
    """Persistent single-line NDJSON RPC client over stdin/stdout."""

    def __init__(
        self,
        core_bin: Optional[str] = None,
        on_log: Optional[Callable[[str], None]] = None,
    ) -> None:
        self._core_bin = core_bin
        self._on_log = on_log
        self._lock = threading.Lock()
        self._write_lock = threading.Lock()
        self._proc: Optional[subprocess.Popen[str]] = None
        self._reader_thread: Optional[threading.Thread] = None
        self._next_req_id = 1
        self._pending: dict[str, Future[dict[str, Any]]] = {}

    def start(self) -> None:
        with self._lock:
            if self._proc is not None and self._proc.poll() is None:
                return
            exe = self._core_bin or resolve_core_binary()
            self._proc = subprocess.Popen(
                [exe, "--worker"],
                stdin=subprocess.PIPE,
                stdout=subprocess.PIPE,
                stderr=subprocess.PIPE,
                text=True,
                encoding="utf-8",
                errors="replace",
                bufsize=1,
            )
            self._reader_thread = threading.Thread(
                target=self._read_loop,
                args=(self._proc,),
                name="nix-app-store-core-reader",
                daemon=True,
            )
            self._reader_thread.start()

    def stop(self) -> None:
        with self._lock:
            proc = self._proc
            self._proc = None
            pending = list(self._pending.values())
            self._pending.clear()
        if proc is not None:
            for stream in (proc.stdin, proc.stdout, proc.stderr):
                try:
                    if stream is not None:
                        stream.close()
                except OSError:
                    pass
            if proc.poll() is None:
                proc.terminate()
                try:
                    proc.wait(timeout=2)
                except subprocess.TimeoutExpired:
                    proc.kill()
                    proc.wait(timeout=2)
        for fut in pending:
            if not fut.done():
                fut.set_exception(CoreError("Core worker stopped."))

    def call_async(
        self,
        op: str,
        params: Optional[dict[str, Any]] = None,
    ) -> Future[dict[str, Any]]:
        self.start()
        payload: dict[str, Any] = dict(params or {})
        payload["op"] = op

        fut: Future[dict[str, Any]] = Future()
        with self._lock:
            if self._proc is None or self._proc.poll() is not None or self._proc.stdin is None:
                fut.set_exception(CoreError("Core worker is not running."))
                return fut
            req_id = f"req-{self._next_req_id}"
            self._next_req_id += 1
            payload["reqId"] = req_id
            self._pending[req_id] = fut
            stdin = self._proc.stdin

        line = json.dumps(payload, separators=(",", ":")) + "\n"
        try:
            with self._write_lock:
                stdin.write(line)
                stdin.flush()
        except OSError as exc:
            with self._lock:
                removed = self._pending.pop(req_id, None)
            if removed is not None and not removed.done():
                removed.set_exception(CoreError(f"Failed writing to core worker: {exc}"))
        return fut

    def call(
        self,
        op: str,
        params: Optional[dict[str, Any]] = None,
        timeout: Optional[float] = None,
    ) -> dict[str, Any]:
        return self.call_async(op, params).result(timeout=timeout)

    def _read_loop(self, proc: subprocess.Popen[str]) -> None:
        assert proc.stdout is not None
        try:
            for raw_line in proc.stdout:
                line = raw_line.strip()
                if not line:
                    continue
                self._handle_line(line)
        finally:
            stderr_text = ""
            if proc.stderr is not None:
                try:
                    stderr_text = proc.stderr.read().strip()
                except OSError:
                    pass
            with self._lock:
                if self._proc is proc:
                    self._proc = None
                waiters = list(self._pending.values())
                self._pending.clear()
            msg = "Core worker exited unexpectedly."
            if stderr_text:
                msg = f"{msg} {stderr_text}"
            for fut in waiters:
                if not fut.done():
                    fut.set_exception(CoreError(msg))

    def _handle_line(self, line: str) -> None:
        try:
            msg = json.loads(line)
        except json.JSONDecodeError:
            return
        if not isinstance(msg, dict):
            return

        kind = msg.get("kind")
        if kind == "log":
            log_line = msg.get("line")
            if isinstance(log_line, str) and self._on_log is not None:
                self._on_log(log_line)
            return

        req_id = msg.get("reqId")
        if not isinstance(req_id, str) or not req_id:
            return
        with self._lock:
            fut = self._pending.pop(req_id, None)
        if fut is None or fut.done():
            return

        if kind == "ok":
            fut.set_result(msg)
        elif kind == "err":
            fut.set_exception(CoreError(str(msg.get("error") or "Operation failed.")))
        else:
            fut.set_exception(CoreError(f"Unknown core worker response kind: {kind}"))
