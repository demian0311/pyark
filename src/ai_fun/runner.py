"""Keep the Ollama server running while this script runs."""

import atexit
import os
import shutil
import subprocess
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
    """Return when Ollama answers. It stops with this script, unless something else uses it."""
    # On eagle, ollama-hold (dotfiles/eagle/llm) shares one server between pi and scripts.
    # Call it even if Ollama is up, so that closing pi does not stop it under this script.
    hold = shutil.which("ollama-hold")
    if hold and not os.environ.get("OLLAMA_HOST"):
        done = subprocess.run([hold, str(os.getpid())], capture_output=True, text=True, check=False)
        if done.returncode:
            raise AiFunError(done.stderr.strip() or "ollama-hold failed")
        return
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
        # A new session keeps Ctrl-C in the script from reaching the server.
        server = subprocess.Popen(
            [binary, "serve"], stdin=subprocess.DEVNULL, stdout=log, stderr=log,
            start_new_session=True,
        )
    atexit.register(server.terminate)
    deadline = time.monotonic() + wait
    while time.monotonic() < deadline:
        if is_running():
            return
        if server.poll() is not None:
            raise AiFunError(f"`ollama serve` exited with {server.returncode}. See {LOG}")
        time.sleep(0.2)
    server.terminate()
    raise AiFunError(f"Ollama did not answer within {wait:.0f}s. See {LOG}")
