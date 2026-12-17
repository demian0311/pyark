"""Your scratch file. Run it with: uv run play.py"""

from ai_fun import connect

gemma = connect()  # starts Ollama if it is not running

print(gemma.ask("Give me three silly names for a pet robot."))
