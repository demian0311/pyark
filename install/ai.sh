#!/usr/bin/env bash
# Optional, not part of `install all`: set up Ollama and the stored models. No network.
#  - the ollama package from store/ai (asks for your password, only when it is missing or older)
#  - the models in manifest/ai.txt, into ~/.ollama/models
#  - a user service and ~/.local/bin/ollama-hold, so Ollama runs only while something uses it
source "$(dirname "$0")/../lib/common.sh"
need pacman systemctl systemd-run curl
dir="$PYARK_STORE/ai"
pkg=$(ls "$dir"/ollama-*.pkg.tar.zst 2>/dev/null || true)
[ -n "$pkg" ] || die "ai: store/ai is empty — run: pyark harvest ai"

have=$(pacman -Q ollama 2>/dev/null | cut -d' ' -f2 || true)
new=$(pacman -Qp "$pkg" | cut -d' ' -f2)
if [ -z "$have" ] || [ "$(vercmp "$new" "$have")" -gt 0 ]; then
  log "ai: installing ollama $new — running sudo (enter your password)"
  sudo pacman -U --needed "$dir"/*.pkg.tar.zst
else
  log "ai: ollama $have is installed"
fi

while read -r m; do
  copy_model "$m" "$dir/models" "$HOME/.ollama/models" || die "ai: $m is not in the store — run: pyark harvest ai"
  log "ai: $m is in ~/.ollama/models"
done < <(manifest ai)

hold="$HOME/.local/bin/ollama-hold"
cmp -s "$PYARK_ROOT/ai/ollama-hold" "$hold" || install -Dm 0755 "$PYARK_ROOT/ai/ollama-hold" "$hold"
unit="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user/ollama.service"
# Restart only on a real change: a running program may be using the server.
changed=
cmp -s "$PYARK_ROOT/ai/ollama.service" "$unit" || { changed=1; install -Dm 0644 "$PYARK_ROOT/ai/ollama.service" "$unit"; }
systemctl --user daemon-reload
[ -z "$changed" ] || systemctl --user try-restart ollama.service
[ "$(systemctl is-enabled ollama.service 2>/dev/null)" != enabled ] ||
  warn "ai: the system-wide Ollama is also on, and uses the same port. Turn it off: sudo systemctl disable --now ollama"

"$hold" $$
while read -r m; do
  OLLAMA_HOST=127.0.0.1:11434 ollama show "$m" >/dev/null || die "ai: Ollama does not list $m"
done < <(manifest ai)
log "ai: ready. Try it: cd $PYARK_ROOT/examples/ai-fun && uv run ai-fun"
