"""`ai-fun` runs a tour of what the model can do. `ai-fun chat` opens a chat."""

import argparse
import json
import os
import shutil
import struct
import sys
import zlib
from datetime import datetime

import ollama
from pydantic import BaseModel

from .model import Model, connect
from .runner import AiFunError


def streaming(model: Model) -> None:
    for text in model.stream("Explain what a local language model is, as a three-line poem."):
        print(text, end="", flush=True)
    print(f"\n[{model.tokens_per_second:.1f} tokens/s]")


class Event(BaseModel):
    who: str
    day: str
    time: str
    place: str
    bring: list[str]


def structured(model: Model) -> None:
    note = "Lunch with Priya on Friday at 12:30, the taco place on Main St. Bring the laptop."
    print(f"Note: {note}")
    event = model.extract(f"Extract the event: {note}", Event)
    print(event.model_dump_json(indent=2))


def current_time() -> str:
    """Get the current local date and time."""
    return datetime.now().strftime("%A %Y-%m-%d %H:%M")


def machine_stats() -> str:
    """Get the CPU count and the free disk space of this computer."""
    free = shutil.disk_usage("/").free / 1e9
    return json.dumps({"cpus": os.cpu_count(), "free_disk_gb": round(free)})


def tools(model: Model) -> None:
    question = "What day is it, and how much free disk space does this computer have?"
    print(f"Question: {question}")
    answer = model.ask_with_tools(
        question,
        [current_time, machine_stats],
        on_call=lambda name, args, result: print(f"  Gemma called {name}({args}) -> {result}"),
    )
    print(answer)


def vision(model: Model) -> None:
    print("Image: a red circle on a blue background, made in Python")
    print(model.ask("Describe this image in one sentence.", image=circle_png()))


def circle_png(size: int = 256) -> bytes:
    middle, radius = size / 2, size / 3
    rows = b"".join(
        b"\0" + b"".join(
            b"\xdc\x28\x28" if (x - middle) ** 2 + (y - middle) ** 2 < radius**2
            else b"\x28\x50\xdc"
            for x in range(size)
        )
        for y in range(size)
    )

    def chunk(kind: bytes, data: bytes) -> bytes:
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))

    header = struct.pack(">IIBBBBB", size, size, 8, 2, 0, 0, 0)
    return (
        b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header)
        + chunk(b"IDAT", zlib.compress(rows)) + chunk(b"IEND", b"")
    )


# name: (title, function, capability the model must report)
DEMOS = {
    "stream": ("Streaming text", streaming, "completion"),
    "json": ("Structured output", structured, "completion"),
    "tools": ("Calling Python functions", tools, "tools"),
    "vision": ("Looking at an image", vision, "vision"),
}


def chat(model: Model) -> None:
    print("Type a message. Press Ctrl-D to quit.")
    history: list[dict] = []
    while True:
        try:
            text = input("\nyou> ").strip()
        except EOFError:
            print()
            return
        if not text:
            continue
        history.append({"role": "user", "content": text})
        reply = ""
        for piece in model.stream(history):
            print(piece, end="", flush=True)
            reply += piece
        print()
        history.append({"role": "assistant", "content": reply})


def main() -> None:
    parser = argparse.ArgumentParser(prog="ai-fun", description=__doc__)
    parser.add_argument("command", nargs="?", default="tour", choices=["tour", "chat", *DEMOS])
    parser.add_argument("-m", "--model", help="model name (default: the first installed Gemma)")
    args = parser.parse_args()
    try:
        model = connect(args.model)
        print(f"{model.name} can do: {', '.join(sorted(model.capabilities))}")
        if args.command == "chat":
            chat(model)
            return
        for name in DEMOS if args.command == "tour" else [args.command]:
            title, demo, needs = DEMOS[name]
            print(f"\n=== {title} ===")
            if needs in model.capabilities:
                demo(model)
            else:
                print(f"Skipped: {model.name} does not report the '{needs}' capability.")
    except (AiFunError, ollama.ResponseError, ConnectionError) as err:
        sys.exit(f"ai-fun: {err}")
    except KeyboardInterrupt:
        print()
