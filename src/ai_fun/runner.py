"""Start the Ollama server if it is not running."""

import os
import shutil
import subprocess
import sys
import time
from pathlib import Path
from urllib.parse import urlsplit

import httpx
import ollama

LOG = Path.home() / ".cache" / "ai-fun" / "ollama.log"
LOCAL_HOSTS = {None, "localhost", "127.0.0.1", "0.0.0.0", "::1", "::"}


class AiFunError(RuntimeError):
    """A problem the user can fix. The message says how."""


def is_running() -> bool:
    try:
        ollama.Client(timeout=2).list()
        return True
    except (ConnectionError, httpx.HTTPError):
        return False


def ensure_running(wait: float = 30) -> None:
    """Return when Ollama answers. Start `ollama serve` first if necessary."""
    if is_running():
        return
    host = os.environ.get("OLLAMA_HOST", "")
    if urlsplit(host if "://" in host else f"//{host}").hostname not in LOCAL_HOSTS:
        raise AiFunError(f"No answer from {host}. Start Ollama on that machine.")
    binary = shutil.which("ollama")
    if not binary:
        raise AiFunError(
            "The `ollama` command is not on this machine's PATH.\n"
            "Install it (https://ollama.com/download), or set OLLAMA_HOST "
            "to the machine that runs it."
        )

    LOG.parent.mkdir(parents=True, exist_ok=True)
    with LOG.open("w") as log:
        # A new session lets the server outlive this script.
        server = subprocess.Popen(
            [binary, "serve"], stdin=subprocess.DEVNULL, stdout=log, stderr=log,
            start_new_session=True,
        )
    deadline = time.monotonic() + wait
    while time.monotonic() < deadline:
        if is_running():
            print(f"Started Ollama. To stop it: kill {server.pid}", file=sys.stderr)
            return
        if server.poll() is not None:
            raise AiFunError(f"`ollama serve` exited with {server.returncode}. See {LOG}")
        time.sleep(0.2)
    server.terminate()
    raise AiFunError(f"Ollama did not answer within {wait:.0f}s. See {LOG}")
