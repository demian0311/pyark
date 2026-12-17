"""Short helpers over the `ollama` client library, for one model."""

import os
from collections.abc import Iterator
from pathlib import Path
from types import FunctionType

import ollama
from pydantic import BaseModel

from .runner import AiFunError, ensure_running


def connect(name: str | None = None) -> "Model":
    """Start Ollama if necessary, then pick a model.

    Order: the `name` argument, AI_FUN_MODEL, the first installed Gemma.
    """
    ensure_running()
    name = name or os.environ.get("AI_FUN_MODEL")
    if not name:
        installed = [m.model for m in ollama.list().models if m.model]
        gemmas = [
            n for n in installed if "gemma" in n.lower() and "embedding" not in n.lower()
        ]
        if not gemmas:
            raise AiFunError(
                f"No Gemma model is installed. Installed: {', '.join(installed) or 'none'}.\n"
                "Run `ollama pull gemma3`, or set AI_FUN_MODEL."
            )
        name = gemmas[0]
    return Model(name)


class Model:
    def __init__(self, name: str):
        self.name = name
        self.capabilities = set(ollama.show(name).capabilities or [])
        self.last: ollama.ChatResponse | None = None  # holds the timings

    def chat(self, messages: list, **extra) -> ollama.Message:
        """Send a conversation and return the reply message."""
        self.last = ollama.chat(self.name, messages, **extra)
        return self.last.message

    def ask(self, prompt: str, image: bytes | str | Path | None = None, **extra) -> str:
        """Ask one question. `image` is PNG/JPEG bytes or a file path."""
        message: dict = {"role": "user", "content": prompt}
        if image is not None:
            message["images"] = [image if isinstance(image, bytes) else Path(image).read_bytes()]
        return self.chat([message], **extra).content or ""

    def stream(self, prompt: str | list, **extra) -> Iterator[str]:
        """Yield the reply in pieces as the model writes it."""
        messages = [{"role": "user", "content": prompt}] if isinstance(prompt, str) else prompt
        for part in ollama.chat(self.name, messages, stream=True, **extra):
            self.last = part
            if part.message.content:
                yield part.message.content

    def extract[T: BaseModel](self, prompt: str, shape: type[T]) -> T:
        """Return the answer as an instance of a pydantic class."""
        reply = self.ask(prompt, format=shape.model_json_schema(), options={"temperature": 0})
        return shape.model_validate_json(reply)

    def ask_with_tools(
        self, prompt: str, tools: list[FunctionType], on_call=None, max_rounds: int = 5
    ) -> str:
        """Let the model call Python functions until it has an answer."""
        by_name = {tool.__name__: tool for tool in tools}
        messages: list = [{"role": "user", "content": prompt}]
        for _ in range(max_rounds):
            reply = self.chat(messages, tools=tools)
            messages.append(reply)
            if not reply.tool_calls:
                return reply.content or ""
            for call in reply.tool_calls:
                name, args = call.function.name, dict(call.function.arguments)
                try:
                    result = by_name[name](**args)
                except Exception as err:  # noqa: BLE001 - the model can read this and correct itself
                    result = f"{type(err).__name__}: {err}"
                if on_call:
                    on_call(name, args, result)
                messages.append({"role": "tool", "tool_name": name, "content": str(result)})
        raise AiFunError(f"No answer after {max_rounds} rounds of tool calls")

    @property
    def tokens_per_second(self) -> float:
        if not self.last or not self.last.eval_duration:
            return 0
        return (self.last.eval_count or 0) / self.last.eval_duration * 1e9
