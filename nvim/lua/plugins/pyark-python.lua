-- pyark: Python layer for LazyVim. `pyark install nvim` copies this file into
-- ~/.config/nvim/lua/plugins/. Everything works offline: ruff and ty are the language
-- servers and come from PATH (pacman packages in the pyark store), debugpy comes from
-- `uv tool`, plugins and treesitter parsers are restored from the store. Mason installs nothing.
-- The lang.python extra itself is registered in lazyvim.json, and its vim.g settings are in
-- lua/config/options.lua; `install_nvim_layer` writes both. Do not import the extra here: it
-- would load after the user's plugins, and LazyVim warns about the import order.

return {
  -- Servers from PATH, never from Mason.
  {
    "neovim/nvim-lspconfig",
    opts = {
      servers = {
        ty = { mason = false },
        ruff = { mason = false },
      },
    },
  },

  -- Parsers pyark harvests while online (harvest/nvim.sh installs exactly this list).
  {
    "nvim-treesitter/nvim-treesitter",
    opts = { ensure_installed = { "python", "toml", "rst", "ninja", "requirements" } },
  },

  -- Debugger: the extra calls dap-python.setup("debugpy-adapter"); that executable is on
  -- PATH from `uv tool install debugpy` (manifest/tools.txt).
}
