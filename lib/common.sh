# Sourced by bin/pyark and every harvest/* install/* script. Bash only.
set -euo pipefail

PYARK_ROOT="${PYARK_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
PYARK_STORE="${PYARK_STORE:-$PYARK_ROOT/store}"   # gitignored; may be a symlink to a USB mount
PYARK_SITE_PORT="${PYARK_SITE_PORT:-8800}"
PYARK_PYDOC_PORT="${PYARK_PYDOC_PORT:-8801}"

log()  { printf '\033[1;34m[pyark]\033[0m %s\n' "$*" >&2; }
warn() { printf '\033[1;33m[pyark]\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31m[pyark]\033[0m %s\n' "$*" >&2; exit 1; }

need() { for c in "$@"; do command -v "$c" >/dev/null || die "missing command: $c"; done; }

# manifest <name>  → the non-comment, non-blank lines of manifest/<name>.txt
manifest() { grep -vE '^\s*(#|$)' "$PYARK_ROOT/manifest/$1.txt"; }

# python_version → the single version in manifest/python.txt (pyark supports exactly one)
python_version() {
  local n; n=$(manifest python | wc -l)
  [ "$n" -eq 1 ] || die "manifest/python.txt must hold exactly one version (has $n)"
  manifest python
}

# stamp <dir>  → writes <dir>/HARVESTED with the date, so `pyark doctor` can report age
stamp() { date -u +%Y-%m-%dT%H:%MZ > "$1/HARVESTED"; }

store_dir() { local d="$PYARK_STORE/$1"; mkdir -p "$d"; printf '%s' "$d"; }

# ensure_uv → sets $UV to the uv binary that matches store/arch (extracted into store/bin),
# falling back to uv on PATH. Harvest and install must use the same uv version, because
# uv's own table decides which Python build URL it asks the mirror for.
ensure_uv() {
  UV="$PYARK_STORE/bin/uv"
  if [ ! -x "$UV" ]; then
    local pkg; pkg=$(ls "$PYARK_STORE"/arch/uv-*.pkg.tar.zst 2>/dev/null | sort -V | tail -1 || true)
    if [ -n "$pkg" ]; then
      mkdir -p "$PYARK_STORE/bin"
      tar -xf "$pkg" -O usr/bin/uv > "$UV" && chmod +x "$UV"
      log "uv: extracted $("$UV" --version) from store/arch"
    elif command -v uv >/dev/null; then
      UV=$(command -v uv); warn "uv: store has no uv package, using $UV ($($UV --version))"
    else
      die "uv: not in store/arch and not on PATH — run: pyark harvest arch"
    fi
  fi
}

# install_nvim_layer → copies nvim/lua/plugins/pyark-*.lua into the live LazyVim config, and
# registers LazyVim's Python extra in lazyvim.json with its vim.g settings in options.lua.
# An import inside lua/plugins/ loads the extra after the user's plugins, and LazyVim warns.
# The extra loads before lua/plugins/, so its vim.g settings only work from options.lua.
# Used by both harvest/nvim.sh (lazy must know the extra's plugins to fetch them) and install/nvim.sh.
NVIM_CONFIG="${NVIM_CONFIG:-${XDG_CONFIG_HOME:-$HOME/.config}/nvim}"
NVIM_DATA="${NVIM_DATA:-${XDG_DATA_HOME:-$HOME/.local/share}/nvim}"
install_nvim_layer() {
  [ -f "$NVIM_CONFIG/lua/config/lazy.lua" ] || die "nvim: $NVIM_CONFIG is not a LazyVim config (Omarchy ships one)"
  mkdir -p "$NVIM_CONFIG/lua/plugins"
  cp "$PYARK_ROOT"/nvim/lua/plugins/pyark-*.lua "$NVIM_CONFIG/lua/plugins/"
  python3 - "$NVIM_CONFIG" <<'PY'
import json, pathlib, re, sys
config = pathlib.Path(sys.argv[1])

options = config / "lua/config/options.lua"
text = options.read_text() if options.exists() else ""
settings = {"lazyvim_python_lsp": "ty", "lazyvim_python_ruff": "ruff"}
missing = [f'vim.g.{k} = "{v}"' for k, v in settings.items()
           if not re.search(rf"^\s*vim\.g\.{k}\s*=", text, re.M)]   # the user's own value wins
if missing:
    if text and not text.endswith("\n"):
        text += "\n"
    text += "\n-- pyark: read by LazyVim's lang.python extra, which loads before lua/plugins/\n"
    options.write_text(text + "\n".join(missing) + "\n")

path = config / "lazyvim.json"
# A file without a version is migrated from v0, which mangles the names of the extras.
data = json.loads(path.read_text()) if path.exists() else {"install_version": 8, "version": 8}
extra = "lazyvim.plugins.extras.lang.python"
if extra not in data.get("extras", []):
    data["extras"] = sorted([*data.get("extras", []), extra])
    path.write_text(json.dumps(data, indent=2, sort_keys=True, ensure_ascii=False) + "\n")
PY
  log "nvim: layer in $NVIM_CONFIG/lua/plugins: $(ls "$PYARK_ROOT"/nvim/lua/plugins | paste -sd' ')"
}

# model_manifest <name:tag>  → path of a model's manifest inside an Ollama models directory
model_manifest() { printf 'manifests/registry.ollama.ai/library/%s/%s' "${1%%:*}" "${1#*:}"; }

# copy_model <name:tag> <from> <to>  → copies one model between Ollama models directories.
# Each file is checked against the sha256 in its name. The manifest goes last, so a model
# that is listed is complete. On btrfs the copy shares disk blocks and takes no extra space.
copy_model() {
  local rel digest blob; rel=$(model_manifest "$1")
  [ -f "$2/$rel" ] || return 1
  mkdir -p "$3/blobs" "$3/$(dirname "$rel")"
  while read -r digest; do
    blob=blobs/sha256-$digest
    [ -f "$3/$blob" ] && continue
    [ -f "$2/$blob" ] || { warn "ai: $2 lacks a file of $1"; return 1; }
    cp --reflink=auto "$2/$blob" "$3/$blob.pyark"
    echo "$digest  $3/$blob.pyark" | sha256sum -c --status || { rm "$3/$blob.pyark"; die "ai: damaged file: $2/$blob"; }
    mv "$3/$blob.pyark" "$3/$blob"
  done < <(grep -oE 'sha256:[0-9a-f]{64}' "$2/$rel" | cut -d: -f2 | sort -u)
  cmp -s "$2/$rel" "$3/$rel" || cp "$2/$rel" "$3/$rel"
}
