# ai-fun

Write Python against a local Gemma model on [Ollama](https://ollama.com) (a program that runs
language models on your own machine). Ollama starts by itself if it is not running,
and stops when the script ends if nothing else uses it.
It uses the official `ollama` client library, which uv gets from the pyark wheel store.

```sh
uv run ai-fun          # tour: streaming, JSON output, tool calls, vision
uv run ai-fun tools    # one demo: stream, json, tools or vision
uv run ai-fun chat     # chat that remembers the conversation
uv run play.py         # your own code goes here
```

The tour skips a demo if the model does not report that capability.

## In your own code

```python
from ai_fun import connect

gemma = connect()
gemma.ask("Why is the sky blue?")
gemma.ask("What is this?", image="photo.jpg")
for text in gemma.stream("Tell me a story"):
    print(text, end="", flush=True)

class Recipe(BaseModel):  # from pydantic import BaseModel
    title: str
    ingredients: list[str]

gemma.extract("Invent a taco recipe", Recipe)

def add(a: int, b: int) -> int:
    """Add two numbers."""
    return a + b

gemma.ask_with_tools("What is 1234 + 5678?", [add])
```

## Settings

- `AI_FUN_MODEL`: the model to use. The default is the first installed Gemma.
- `OLLAMA_HOST`: the server address. The default is `127.0.0.1:11434`.

On eagle, `ollama-hold` (from `dotfiles/eagle/llm`) starts Ollama. Its log is `journalctl --user -u ollama`.
On other machines the script runs `ollama serve`, and the log is `~/.cache/ai-fun/ollama.log`.
