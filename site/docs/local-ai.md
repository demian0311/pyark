---
icon: material/robot-outline
---

# Local AI

A small language model, Gemma, that runs on this machine with no cloud service. This part is optional: the other `pyark` commands do not install it. It needs about 12 GB of disk for the store and the model together (about 6 GB on btrfs, which shares the copy), and about 6 GB of free memory.

## :material-download-outline: Set it up

```bash
pyark harvest ai     # online: Ollama (the program that runs the model) and Gemma, 6.1 GB
pyark install ai     # online or offline; asks for your password to install Ollama
```

## :material-language-python: Use it from Python

```bash
cd ~/code/pyark/examples/ai-fun
uv run ai-fun        # demos: streaming, structured output, function calls, images
uv run play.py       # your own code
```

In your own project, run `uv add ollama` and start the server with `ollama-hold` (below).

## :material-power: It runs only when something needs it

`ollama-hold <process id>` starts Ollama and stops it when that process exits. `ai-fun` does this for you. To use `ollama` commands yourself, type `ollama-hold` first. Ollama then runs until you close that terminal.

```bash
ollama-hold
ollama run gemma4:e4b-it-qat
systemctl --user list-units 'ollama-hold-*'   # what is keeping it on
journalctl --user -u ollama -n 50             # its log
```

Do not enable the system-wide `ollama` service that comes with the package. It would run all the time, on the same port.

## :material-scale-balance: What to expect

About 4 tokens (word pieces) a second on a 2017 laptop with a 2-core i5, so a short answer takes 30 seconds to a minute. Good for fixing a small function, explaining an error, short text and simple questions. Structured output has the right shape, but check the values.

## :material-swap-horizontal: Use another model

Put its name from the [Ollama library](https://ollama.com/library) in `manifest/ai.txt`, then run both commands again.

## :material-delete-outline: Remove it

```bash
rm -r ~/.ollama ~/code/pyark/store/ai
rm ~/.config/systemd/user/ollama.service ~/.local/bin/ollama-hold
systemctl --user daemon-reload
sudo pacman -R ollama
```
