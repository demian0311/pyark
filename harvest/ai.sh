#!/usr/bin/env bash
# Optional, not part of `harvest all`: fetch the Ollama package and the models in
# manifest/ai.txt into store/ai. Needs no root. A temporary Ollama, run from the fetched
# package, downloads the models, so Ollama does not have to be installed here.
source "$(dirname "$0")/../lib/common.sh"
need pacman curl gpgv

dir=$(store_dir ai); models="$dir/models"
tmp=$(mktemp -d); server=
trap '[ -n "$server" ] && kill "$server" 2>/dev/null && wait "$server"; rm -rf "$tmp"' EXIT

mapfile -t urls < <(pacman -Sp --noconfirm ollama)
[ "${#urls[@]}" -gt 0 ] || die "ai: pacman -Sp returned no URLs (sync db stale? run: sudo pacman -Sy)"
keep=()
for u in "${urls[@]}"; do
  f="$dir/$(basename "$u")"; keep+=("$f" "$f.sig")
  if [ -s "$f" ] && [ -s "$f.sig" ]; then log "ai: have $(basename "$f")"; continue; fi
  log "ai: fetching $(basename "$f")"
  curl -fsSL --retry 3 -o "$f.part" "$u"
  curl -fsSL --retry 3 -o "$f.sig" "$u.sig"
  gpgv -q --keyring /etc/pacman.d/gnupg/pubring.gpg "$f.sig" "$f.part" 2>/dev/null || die "ai: bad signature on $(basename "$f")"
  mv "$f.part" "$f"
done
for f in "$dir"/*.pkg.tar.zst*; do   # drop replaced versions
  [[ " ${keep[*]} " == *" $f "* ]] || rm "$f"
done

tar --zstd -xf "$(ls "$dir"/ollama-*.pkg.tar.zst)" -C "$tmp" usr
# A model Ollama already has on this machine is copied, not downloaded again.
while read -r m; do
  copy_model "$m" "$HOME/.ollama/models" "$models" && log "ai: $m copied from ~/.ollama" || true
done < <(manifest ai)

export OLLAMA_HOST=127.0.0.1:11435 OLLAMA_MODELS="$models"
HOME="$tmp" "$tmp/usr/bin/ollama" serve >"$tmp/log" 2>&1 & server=$!
for _ in {1..60}; do curl -sf -o /dev/null "http://$OLLAMA_HOST/api/version" && break; sleep 0.25; done
kill -0 "$server" 2>/dev/null || { tail -5 "$tmp/log" >&2; die "ai: the temporary Ollama did not start"; }
while read -r m; do
  log "ai: pulling $m (only what is missing or changed)"
  HOME="$tmp" "$tmp/usr/bin/ollama" pull "$m" </dev/null
done < <(manifest ai)
# Drop models that manifest/ai.txt no longer lists, so a swapped model does not stay in the store.
HOME="$tmp" "$tmp/usr/bin/ollama" list | awk 'NR > 1 { print $1 }' | while read -r m; do
  manifest ai | grep -qxF "$m" && continue
  log "ai: removing $m (no longer in manifest/ai.txt)"
  HOME="$tmp" "$tmp/usr/bin/ollama" rm "$m" </dev/null >/dev/null
done

stamp "$dir"
log "ai: $(manifest ai | wc -l) model(s) and Ollama in store ($(du -sh "$dir" | cut -f1))"
