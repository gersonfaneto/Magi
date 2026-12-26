# Nix run wrapper for @config/nvim

**Session ID:** ses_d4b78d617ffeBf5wcKQ6J9fXWW
**Created:** 12/26/2026, 7:44:46 PM
**Updated:** 12/26/2026, 8:04:07 PM

---

## User

Wrap @config/nvim/ in a way I can run it from any setup using 'nix run' or 'nix shell'.

---

## Assistant

_Thinking:_

The user wants to wrap `config/nvim/` so it can be run from any setup via `nix run` or `nix shell`. We're in plan mode. Need to explore the repo to understand how packages are built, what's in config/nvim, especially AGENTS.md, nvim-pack-lock.json (maybe uses a plugin manager?), init.lua, and existing packages/overlays. Let's investigate.

**Tool: shell**

**Input:**
```json
{
  "command": "ls -la packages overlays; echo ---; cat config/nvim/AGENTS.md; echo ---; cat config/nvim/nvim-pack-lock.json; echo ---; cat config/nvim/init.lua"
}
```

overlays:
total 4
drwxr-xr-x. 1 gerson gerson   58 Dec 15 13:05 .
drwxr-xr-x. 1 gerson gerson  512 Dec 18 12:07 ..
-rw-r--r--. 1 gerson gerson 1801 Dec 15 13:05 cached-nix-shell.nix
-rw-r--r--. 1 gerson gerson    0 Dec 15 13:05 .git-keep

packages:
total 48
drwxr-xr-x. 1 gerson gerson  308 Dec 18 07:51 .
drwxr-xr-x. 1 gerson gerson  512 Dec 18 12:07 ..
-rw-r--r--. 1 gerson gerson 2710 Dec 15 13:05 eden-nightly.nix
-rw-r--r--. 1 gerson gerson 1153 Dec 15 13:05 es-de.nix
-rw-r--r--. 1 gerson gerson 1056 Dec 15 13:05 fself.nix
-rw-r--r--. 1 gerson gerson    0 Dec 15 13:05 .git-keep
-rw-r--r--. 1 gerson gerson 1410 Dec 15 13:05 installer.nix
drwxr-xr-x. 1 gerson gerson   56 Dec 15 13:05 iosevka-minimal
-rw-r--r--. 1 gerson gerson 5702 Dec 18 07:44 _janet.nix
-rw-r--r--. 1 gerson gerson  120 Dec 15 13:05 judge.nix
-rw-r--r--. 1 gerson gerson  366 Dec 15 13:05 magi.nix
-rw-r--r--. 1 gerson gerson  967 Dec 15 13:05 pkg2zip.nix
-rw-r--r--. 1 gerson gerson 1518 Dec 15 13:05 psxtract.nix
-rw-r--r--. 1 gerson gerson 1652 Dec 15 13:05 rom-patcher.nix
-rw-r--r--. 1 gerson gerson  652 Dec 18 07:51 theme-palettes.nix
---
# AGENTS.md

Instructions for AI coding agents working in this Neovim configuration repository.

## Build / Lint / Test

```bash
# Check formatting (required before submitting changes)
make format-check

# Auto-fix formatting
make format

# Lint all Lua files (must pass with 0 warnings, 0 errors)
make lint

# Run both format-check and lint
make
```

This is a Neovim config, not a standalone application. There is no build step, no test suite, and no CI/CD pipeline. To verify changes work, restart Neovim and check `:messages` for errors.

## Project Structure

```
lua/minimal/
  core/          # Core config (opts, keymaps, autocmds, pack, lsp, etc.)
  pack/          # Plugin specs + resources
    specs/start/ # Plugins loaded immediately
    specs/opt/   # Plugins loaded lazily
    res/         # Per-plugin resources (snippets, DAP configs, test strategies)
  plugin/        # Custom built-in plugins (winbar, im, session, etc.)
  utils/         # Shared utility modules (fs, hl, lsp, str, load, etc.)
```

Entry point: `init.lua` (at repo root). All Lua code lives under `lua/minimal/`.

## Code Style

### Lua runtime

Target: **LuaJIT** (Neovim's embedded runtime). Do not use Lua 5.2+ features (`goto`, `_ENV`, bit32, etc.).

### Module convention

Always return a table from a Lua file. Never return a bare function for extensibility.

```lua
-- Bad
return function() end

-- Good
local M = {}
function M.foo() end
return M
```

### Plugin specs

Plugin spec files under `lua/minimal/pack/specs/{start,opt}/` return a single table:

```lua
---@type minimal.pack.spec
return {
  src = 'https://github.com/author/plugin.nvim',
  data = {
    deps = { ... },        -- other plugin src URLs
    keys = { ... },        -- keymaps to trigger lazy load
    cmds = { ... },        -- commands to trigger lazy load
    events = { ... },      -- events to trigger lazy load
    init = function(spec, path) end,   -- runs at startup
    preload = function() end,          -- runs before plugin loads
    postload = function() end,         -- runs after plugin loads
  },
}
```

Plugins under `lua/minimal/pack/specs/{start,opt}/` are required at different times:

- Plugins specs under `lua/minimal/pack/specs/start/` will be required immediately on startup
- Plugins specs under `lua/minimal/pack/specs/opt/` will be required after a short time after `UIEnter`, unless a file is provided to nvim in cmdline

Tip: Consider adding new plugins under `lua/minimal/pack/specs/opt` first to optimize startup speed

Pitfall: Notice that the `start` and `opt` directories only controls when a plugin spec is required and manged by `vim.pack`, this is different from plugin's actual loading time controlled by `keys`, `cmds`, `events`, `init`, etc.

### `init.lua` entry points

Submodules use `init.lua` as the entry point. This file `require()`s sibling modules and returns a table with the public API (often just a `setup()` function).

```lua
-- lua/minimal/plugin/foo/init.lua
local configs = require('minimal.plugin.foo.configs')
local utils = require('minimal.plugin.foo.utils')

local function setup(opts)
  -- ...
end

return { setup = setup }
```

### Resource files

Non-code resource files (snippets, DAP configs, test strategies, projectionist configs) live under `lua/minimal/pack/res/`, organized by the plugin they serve.

### Lazy-loading

Use `require('minimal.utils.load')` helpers to defer loading. Do NOT call `require()` for heavy modules at startup unless they are in `core/` or `start/` specs.

```lua
local load = require('minimal.utils.load')
load.on_events('FileType', 'minimal.core.treesitter')  -- lazy load on event
load.on_cmds('MyCommand', 'minimal.module')            -- lazy load on command
load.on_keys('<Leader>x', 'minimal.module')             -- lazy load on key
```

### Backend auto-detection pattern

When a plugin needs platform-specific backends (e.g., `minimal.plugin.im`), use a `backends/` subdirectory with:

- `backends/init.lua` -- defines a base class and a `detect()` function that discovers and instantiates available backends
- `backends/<name>.lua` -- each backend, returning a class table with a `:new()` constructor

### Class pattern

Define classes with `__index = self` and a `:new()` constructor using `setmetatable(..., self)`. Return the class as a named field: `{ ClassName = ClassName }`.

```lua
local Foo = {}
Foo.__index = Foo

function Foo:new()
  return setmetatable({}, self)
end

function Foo:method()
end

return { Foo = Foo }
```

Always use `:` for both definition and invocation of methods. If `self` is unused, suppress the luacheck warning:

```lua
function Foo:detect() -- luacheck: no unused args
```

### Types

Use LuaLS annotations on all module tables and functions:

Always prefer the most precise available type. Use generated API types,
including nested field types, instead of broad types such as `table` or `any`
when an accurate type is available.

```lua
---@class minimal.utils.fs
local M = {}

---Read file contents
---@param path string
---@return string?
function M.read_file(path)
end
```

### Naming conventions

- Module paths: `minimal.<category>.<name>` (e.g., `minimal.utils.fs`, `minimal.plugin.winbar`)
- Local variables: `snake_case`
- Functions: `snake_case`
- Constants: `snake_case` (no ALL_CAPS)
- Augroup names: `minimal.<plugin>` or `minimal.<plugin>.<feature>` (e.g., `minimal.oil`, `minimal.winbar`)
- Private helpers: no underscore prefix convention; use `local function` scope

### Error handling

- Use `pcall()` (or `vim.npcall()`) for operations that may fail
- Use `vim.notify(msg, vim.log.levels.WARN)` for user-facing warnings
- Check `vim.api.nvim_buf_is_valid(buf)` and `vim.api.nvim_win_is_valid(win)` before operating on buffers/windows
- Use `vim.schedule_wrap()` for callbacks that touch buffer/window state from async contexts

### Formatting

- Indent: 2 spaces (no tabs)
- Max line width: 79 columns
- Quotes: single quotes preferred (`AutoPreferSingle`)
- Use `-- stylua: ignore start` / `-- stylua: ignore end` blocks for deliberate alignment (e.g., keymap tables)
- End files with a trailing newline (LF)

### Linting

Run `luacheck -q .` before completing work. The `.luacheckrc` configures:

- Standard: `luajit`
- Global: `vim`
- Max line length: disabled (stylua handles this)

### Dependencies

Do not add new plugin dependencies without clear justification. Plugin specs reference source repos via HTTPS URLs; lockfile is `nvim-pack-lock.json`. The project targets Neovim nightly (0.13+). Always check `nvim-version.txt` before using bleeding-edge APIs.
---
{
  "plugins": {
    "LuaSnip": {
      "rev": "0abc8f390b278c3b4aabc4c004ac8a088b65cf24",
      "src": "https://github.com/L3MON4D3/LuaSnip"
    },
    "blink.cmp": {
      "rev": "78336bc89ee5365633bcf754d93df01678b5c08f",
      "src": "https://github.com/saghen/blink.cmp",
      "version": "1.0.0 - 2.0.0"
    },
    "cellular-automaton.nvim": {
      "rev": "1606e9d5d04ff254023c3f3c62842d065708d6d3",
      "src": "https://github.com/Eandrju/cellular-automaton.nvim"
    },
    "conjure": {
      "rev": "f01c94468247439b6b1067560a9a3e19e96e06d5",
      "src": "https://github.com/Olical/conjure"
    },
    "everforest": {
      "rev": "85a86eb62409e3ec88713bff3d1b9d7374e112e4",
      "src": "https://github.com/sainnhe/everforest"
    },
    "fugitive-gitlab.vim": {
      "rev": "effc1fcb81803aa9c1322b089c7f7a2b53cf3dcc",
      "src": "https://github.com/shumphrey/fugitive-gitlab.vim"
    },
    "fzf-lua": {
      "rev": "c67fadd9a24230417267e4f9068227e093c0be2b",
      "src": "https://github.com/ibhagwan/fzf-lua"
    },
    "gitsigns.nvim": {
      "rev": "fd780920613e541cbdfac41bf711583ed49f9249",
      "src": "https://github.com/lewis6991/gitsigns.nvim"
    },
    "gruvbox-material": {
      "rev": "11d779b26a9ab2b3db8c22c6ac9fb6e8ed4fea79",
      "src": "https://github.com/sainnhe/gruvbox-material"
    },
    "image.nvim": {
      "rev": "365e2ace0f619164ae6fd2f6f1d2807775dd6849",
      "src": "https://github.com/3rd/image.nvim"
    },
    "img-clip.nvim": {
      "rev": "99848daf801789dbebe2192b475eb887d375002c",
      "src": "https://github.com/HakonHarnes/img-clip.nvim"
    },
    "intellij-lsp.nvim": {
      "rev": "ceed046c2e058696d20c30744bb6325cb430db3f",
      "src": "https://github.com/JetBrains/intellij-lsp.nvim"
    },
    "janet.vim": {
      "rev": "28135b2418d7da0fa4bea48db5ec112cf3fbf58d",
      "src": "https://github.com/janet-lang/janet.vim"
    },
    "markdown-preview.nvim": {
      "rev": "a923f5fc5ba36a3b17e289dc35dc17f66d0548ee",
      "src": "https://github.com/iamcco/markdown-preview.nvim"
    },
    "molten-nvim": {
      "rev": "bedea63819c618e007e7c40059fc6e72d598c8df",
      "src": "https://github.com/benlubas/molten-nvim"
    },
    "nvim-colorizer.lua": {
      "rev": "72a05f62c52241bc7441c820eb53946f92b2e6a4",
      "src": "https://github.com/NvChad/nvim-colorizer.lua"
    },
    "nvim-dap": {
      "rev": "cfa2d58f4537aca6ca83e2de1a0d9f1491121264",
      "src": "https://github.com/mfussenegger/nvim-dap"
    },
    "nvim-dap-ui": {
      "rev": "cc9dd33aade7f20bae414d0cba163bc60d4d4b43",
      "src": "https://github.com/rcarriga/nvim-dap-ui"
    },
    "nvim-metals": {
      "rev": "a4b20656bf1014404dd63bf9fd5f22fcc50fee52",
      "src": "https://github.com/scalameta/nvim-metals"
    },
    "nvim-nio": {
      "rev": "edcc181a875301dd21840189aa2f2f9ad69fc172",
      "src": "https://github.com/nvim-neotest/nvim-nio"
    },
    "nvim-surround": {
      "rev": "8b47db616ef658b8fc27e61db2896aa2f40134de",
      "src": "https://github.com/kylechui/nvim-surround"
    },
    "nvim-treesitter": {
      "rev": "d4a9b23a383266bdb0bfb42d565f31e83f27be5e",
      "src": "https://github.com/nvim-treesitter/nvim-treesitter",
      "version": "'main'"
    },
    "nvim-treesitter-endwise": {
      "rev": "8fe8a95630f4f2c72a87ba1927af649e0bfaa244",
      "src": "https://github.com/RRethy/nvim-treesitter-endwise"
    },
    "nvim-treesitter-incremental-selection": {
      "rev": "407807b3fa28611620389ac4e2b43de70159b656",
      "src": "https://github.com/shushtain/nvim-treesitter-incremental-selection"
    },
    "nvim-treesitter-textobjects": {
      "rev": "5c7b0263797dfd1bd6202f2b219f3b53a80b2187",
      "src": "https://github.com/nvim-treesitter/nvim-treesitter-textobjects",
      "version": "'main'"
    },
    "nvim-web-devicons": {
      "rev": "ec309a0eaff6ea967e58c275996155ab5c16938d",
      "src": "https://github.com/kyazdani42/nvim-web-devicons"
    },
    "oil.nvim": {
      "rev": "d3733d933833a0e59b813ecec99341527adf0c28",
      "src": "https://github.com/stevearc/oil.nvim"
    },
    "one-small-step-for-vimkind": {
      "rev": "1af6ffb9b5229a856e8090fa2f690e0931a5aace",
      "src": "https://github.com/jbyuki/one-small-step-for-vimkind"
    },
    "onedark.nvim": {
      "rev": "df4792accde9db0043121f32628bcf8e645d9aea",
      "src": "https://github.com/navarasu/onedark.nvim"
    },
    "otter.nvim": {
      "rev": "0b38ccef44a805e8b378f5f6ce38aad0642c9366",
      "src": "https://github.com/jmbuhr/otter.nvim"
    },
    "plenary.nvim": {
      "rev": "74b06c6c75e4eeb3108ec01852001636d85a932b",
      "src": "https://github.com/nvim-lua/plenary.nvim"
    },
    "quicker.nvim": {
      "rev": "4a6883cb13fe097a20a046eb55f6dffd239276e3",
      "src": "https://github.com/stevearc/quicker.nvim"
    },
    "transparent.nvim": {
      "rev": "792b1d6caff49ba0c166921d78495273d25a7edd",
      "src": "https://github.com/xiyaowong/transparent.nvim"
    },
    "treesj": {
      "rev": "9f349ba62c524f065d6f43254d731ddf8319b9bf",
      "src": "https://github.com/Wansmer/treesj"
    },
    "ts-autotag.nvim": {
      "rev": "6178353d9003e91eb053d69cf9a4d72e28137daa",
      "src": "https://github.com/tronikelis/ts-autotag.nvim"
    },
    "ultimate-autopair.nvim": {
      "rev": "6b58234de921437836efe27714b2026ed2ee235a",
      "src": "https://github.com/altermo/ultimate-autopair.nvim"
    },
    "vim-conjoin": {
      "rev": "14ad4e6321b43f9518a2dc99ed705895eef8800b",
      "src": "https://github.com/flwyd/vim-conjoin"
    },
    "vim-dispatch": {
      "rev": "a2ff28abdb2d89725192db5b8562977d392a4d3f",
      "src": "https://github.com/tpope/vim-dispatch"
    },
    "vim-easy-align": {
      "rev": "9815a55dbcd817784458df7a18acacc6f82b1241",
      "src": "https://github.com/junegunn/vim-easy-align"
    },
    "vim-fugitive": {
      "rev": "3b753cf8c6a4dcde6edee8827d464ba9b8c4a6f0",
      "src": "https://github.com/tpope/vim-fugitive"
    },
    "vim-projectionist": {
      "rev": "5ff7bf79a6ef741036d2038a226bcb5f8b1cd296",
      "src": "https://github.com/tpope/vim-projectionist"
    },
    "vim-rhubarb": {
      "rev": "5496d7c94581c4c9ad7430357449bb57fc59f501",
      "src": "https://github.com/tpope/vim-rhubarb"
    },
    "vim-sleuth": {
      "rev": "be69bff86754b1aa5adcbb527d7fcd1635a84080",
      "src": "https://github.com/tpope/vim-sleuth"
    },
    "vim-table-mode": {
      "rev": "bb025308a45c67c7c8f0763ba37bc2ee3f534df0",
      "src": "https://github.com/dhruvasagar/vim-table-mode"
    },
    "vim-test": {
      "rev": "3afb1cf5cd3013e8822e6eecf612fc36c974a98f",
      "src": "https://github.com/vim-test/vim-test"
    },
    "vimtex": {
      "rev": "bd0788f13c23337dae815e21f1f283cb79753ac7",
      "src": "https://github.com/lervag/vimtex"
    },
    "which-key.nvim": {
      "rev": "3aab2147e74890957785941f0c1ad87d0a44c15a",
      "src": "https://github.com/folke/which-key.nvim"
    }
  }
}
---
-- Prevent loading lua files from the current directory.
-- E.g. when cwd is `lua/pack/specs/opt/`, `require('nvim-web-devicons')` will
-- load the local `nvim-web-devicons.lua` config file instead of the plugin
-- itself. This will confuse plugins that depends on `nvim-web-devicons`.
-- Subsequent calls to nvim-web-devicons' function may fail.
-- Remove the current directory from `package.path` to avoid errors.
package.path = package.path:gsub('%./%?%.lua;?', '')

-- Enable faster lua loader using byte-compilation
-- https://github.com/neovim/neovim/commit/2257ade3dc2daab5ee12d27807c0b3bcf103cd29
vim.loader.enable()

require('minimal.core.opts')
require('minimal.core.keymaps')
require('minimal.core.autocmds')
require('minimal.core.pack')

local load = require('minimal.utils.load')

load.on_events('FileType', 'minimal.core.treesitter')
load.on_events('DiagnosticChanged', 'minimal.core.diagnostic')

-- LSP setup resolves every server configuration. Let the initial buffer and
-- its UI finish loading before doing this work; highlighting stays synchronous.
-- stylua: ignore start
load.on_events( 'FileType', 'minimal.core.lsp', load.schedule_wrap(function() require('minimal.core.lsp') end))
-- stylua: ignore end

require('vim._core.ui2').enable({
  enable = true,
  msg = { targets = 'msg' },
})


**Tool: shell**

**Input:**
```json
{
  "command": "ls config/nvim/lua; echo ---; find config/nvim/lua -maxdepth 2 -type f | head -100; echo ---; cat config/nvim/README.md; echo ---; cat config/nvim/Makefile"
}
```

minimal
---
---
## Neovim :: M Λ C R O

[**Neovim :: M Λ C R O**](./) is a collection of neovim configuration files inspired
by [Emacs / N Λ N O](https://github.com/rougier/nano-emacs).

The goal of macro-neovim is to provide a clean and elegant user interface
while remaining practical for daily tasks, striking a balance between a
streamlined design and effective functionality. See [showcases](#showcases) to
get a glimpse of the basic usage and what this configuration looks like.

This is a highly personalized and opinionated neovim configuration, not a
distribution. While it's not meant for direct use, you're welcome to fork,
experiment, and adapt it to your liking. Feel free to use it as a starting
point for your configuration or borrow elements you find useful. Issues and PRs
are welcome.

Currently only tested on Linux (X11/Wayland/TTY) and Android (Termux).

<center>
    <img src="https://github.com/Bekaboo/nvim/assets/76579810/299137e7-9438-489b-b98b-7211a62678ae" width=46%>  
    <img src="https://github.com/Bekaboo/nvim/assets/76579810/9e546e33-7678-47e2-8a80-368d7c59534a" width=46%>
</center>

<!--toc:start-->

- [Features](#features)
- [Requirements and Dependencies](#requirements-and-dependencies)
  - [Basic](#basic)
  - [Tree-sitter](#tree-sitter)
  - [LSP](#lsp)
    - [LSP Installation](#lsp-installation)
    - [LSP Configuration](#lsp-configuration)
    - [LSP Activation](#lsp-activation)
  - [DAP](#dap)
    - [DAP Installation](#dap-installation)
    - [DAP Configuration](#dap-configuration)
    - [DAP Activation](#dap-activation)
  - [Formatter](#formatter)
- [Installation](#installation)
- [Troubleshooting](#troubleshooting)
- [Performance](#performance)
  - [Big Files](#big-files)
- [Uninstallation](#uninstallation)
- [Config Structure](#config-structure)
- [Tweaking this Configuration](#tweaking-this-configuration)
  - [Managing Plugins with Groups](#managing-plugins-with-groups)
  - [Installing Packages to an Existing Module](#installing-packages-to-an-existing-module)
  - [Installing Packages to a New Module](#installing-packages-to-a-new-module)
  - [General Settings and Options](#general-settings-and-options)
  - [Environment Variables](#environment-variables)
  - [Keymaps](#keymaps)
  - [Colorschemes](#colorschemes)
  - [Auto Commands](#auto-commands)
  - [LSP Server Configurations](#lsp-server-configurations)
  - [DAP Configurations](#dap-configurations)
  - [Snippets](#snippets)
  - [Enabling VSCode Integration](#enabling-vscode-integration)
- [Appendix](#appendix)
  - [Showcases](#showcases)
  - [Default Plugins of Choice](#default-plugins-of-choice)
    - [Third Party Plugins](#third-party-plugins)
    - [Builtin Plugins](#builtin-plugins)
  - [Startuptime](#startuptime)

<!--toc:end-->

## Features

- Simple & modular design
  - Builtin `vim.pack()` as plugin manager
  - Manage each plugin in separate files under
    [`lua/minimal/pack/specs/start`](lua/minimal/pack/specs/start) or
    [`lua/minimal/pack/specs/opt`](lua/minimal/pack/specs/opt)
- Clean and uncluttered UI, including customized versions of:
  - [winbar](lua/minimal/plugin/winbar)
  - [statusline](lua/minimal/plugin/statusline.lua)
  - [statuscolumn](lua/minimal/plugin/statuscolumn.lua)
  - [colorschemes](colors)
  - [intro message](lua/minimal/plugin/intro.lua)
- [VSCode-Neovim](https://github.com/vscode-neovim/vscode-neovim) integration, makes you feel at home in VSCode when you
  occasionally need it
- Massive [TeX math snippets](lua/minimal/pack/res/luasnip/snippets/tex.lua)
- Jupyter Notebook integration: edit notebooks like markdown files, run code in
  cells with simple commands and shortcuts
- Optimization for large files, open any file larger than 100 MB and edit like
  butter (see [big files](#big-files))
- Fast startup around [~25 ms](#startuptime)

## Requirements and Dependencies

### Basic

- [Neovim](https://github.com/neovim/neovim) 0.12, for exact version see [nvim-version.txt](nvim-version.txt)
- [Git](https://git-scm.com/)
- [GCC](https://gcc.gnu.org/) or [Clang](https://clang.llvm.org/) for building treesitter parsers and some libs
- [Fd](https://github.com/sharkdp/fd), [Ripgrep](https://github.com/BurntSushi/ripgrep), and [Fzf](https://github.com/junegunn/fzf) for fuzzy search
- [Node.js](https://nodejs.org/en) for installing dependencies for [markdown-preview.nvim](https://github.com/iamcco/markdown-preview.nvim)
- [Pynvim](https://github.com/neovim/pynvim) for accessing some Python utility functions, e.g. [`shlex.split()`](https://docs.python.org/3/library/shlex.html#shlex.split), see `split()` in [`lua/minimal/utils/cmd.lua`](lua/minimal/utils/cmd.lua).
- [Pynvim](https://github.com/neovim/pynvim), [Jupyter Client](https://github.com/jupyter/jupyter_client), and [IPython Kernel](https://github.com/ipython/ipykernel) for Python support
- [Jupytext](https://github.com/mwouts/jupytext) for editing Jupyter notebooks
- [Rust](https://www.rust-lang.org/) tool chain for building [blink.cmp](https://github.com/Saghen/blink.cmp)'s fuzzy-matching lib
- A decent terminal emulator
- A nerd font, e.g. [JetbrainsMono Nerd Font](https://github.com/ryanoasis/nerd-fonts/tree/master/patched-fonts/JetBrainsMono).
  This is optional as nerd icons are disabled by default, to enable it, set the
  environment variable `$NVIM_NF`, see [environment variables](#environment-variables)

### Build Neovim-Nightly From Source on Android Termux

```sh
pkg i build-essential cmake luajit ninja git
git clone --filter=blob:none https://github.com/neovim/neovim.git && cd neovim
make CMAKE_BUILD_TYPE=RelWithDebInfo \
    DEPS_CMAKE_FLAGS='-DUSE_BUNDLED_LUAJIT=OFF -DUSE_BUNDLED_LUA=OFF'
make CMAKE_EXTRA_FLAGS="-DCMAKE_INSTALL_PREFIX='$HOME/.local'" install
```

Neovim will be installed under `~/.local/bin`, make sure it is in your `$PATH`.

### Tree-sitter

Tree-sitter installation and configuration are handled by [nvim-treesitter](https://github.com/nvim-treesitter/nvim-treesitter).

Requires a C compiler, e.g. [GCC](https://gcc.gnu.org/) or [Clang](https://clang.llvm.org/), for building parsers.

To add or remove support for a language, install or uninstall the corresponding
parser using `:TSInstall` or `:TSUninstall`.

To make the change permanent, add or remove corresponding parsers in the
`ensure_installed` field in the call to nvim-treesitter's `setup()` function,
see [lua/minimal/pack/specs/opt/nvim-treesitter.lua](lua/minimal/pack/specs/opt/nvim-treesitter.lua).

### LSP

There are three steps to enable a LSP:

1. [Installation](#lsp-installation): install the language server on your
   system
2. [Configuration](#lsp-configuration): add the language server config to
   [after/lsp](after/lsp) so that neovim knows how to launch the language
   server
3. [Activation](#lsp-activation): call `vim.lsp.enable('<language-server>') `
   to let neovim automatically launch the language server based on filetypes or
   root markers/directories.

#### LSP Installation

This config does not use an LSP installer, e.g. [mason.nvim](https://github.com/mason-org/mason.nvim)
because I believe it is the system package manager's responsibility to manage
external dependencies, e.g. language servers.

For LSP support, install the following language servers manually using your
favorite package manager:

- Bash: [BashLS](https://github.com/bash-lsp/bash-language-server)

  ```sh
  sudo pacman -S bash-language-server # example for Arch Linux
  ```

  Also install [ShellCheck](https://www.shellcheck.net/) for extra
  linting.

- C/C++: [Clang](https://clang.llvm.org/)

- Lua: [LuaLS](https://github.com/LuaLS/lua-language-server)

- Python: one of

  - [Jedi Language Server](https://github.com/pappasam/jedi-language-server)
  - [Python LSP Server](https://github.com/python-lsp/python-lsp-server)
  - [Pyright](https://github.com/microsoft/pyright)

- Rust: [Rust Analyzer](https://rust-analyzer.github.io/)

- LaTeX: [TexLab](https://github.com/latex-lsp/texlab)

- VimL: [VimLS](https://github.com/iamcco/vim-language-server)

- Markdown: [Marksman](https://github.com/artempyanykh/marksman)

- Go: [Gopls](https://github.com/golang/tools/tree/master/gopls)

- Typescript: [Typescript Language Server](https://github.com/typescript-language-server/typescript-language-server) and [Biome](https://biomejs.dev/)

- General-purpose language server: [EFM Language Server](https://github.com/mattn/efm-langserver)

  - Already configured for
    - [Black](https://github.com/psf/black) (formatter)
    - [Shfmt](https://github.com/mvdan/sh) (formatter)
    - [Fish-indent](https://fishshell.com/docs/current/cmds/fish_indent.html) (formatter)
    - [StyLua](https://github.com/JohnnyMorganz/StyLua) (formatter)
    - [Gofmt](https://pkg.go.dev/cmd/gofmt) (formatter)
    - [Golangcli-lint](https://github.com/golangci/golangci-lint) (linter)
    - [Prettier](https://prettier.io/) (formatter)
    - [Eslint](https://eslint.org/) (linter)
    - ...

#### LSP Configuration

Configs for each language server are defined under [after/lsp](after/lsp). They
can be retrieved with `vim.lsp.config['<language-server>']`

e.g. to print out the config for clangd, use:

```vim
:lua =vim.lsp.config['clangd']
```

#### LSP Activation

Neovim does not automatically start language servers by default. To make this
happen, you have to call `vim.lsp.enable('<language-server>')`, e.g. for clangd:

```lua
vim.lsp.enable('clangd') -- requires `after/lsp/clangd.lua`
```

This is already done in [lua/minimal/core/lsp.lua](lua/minimal/core/lsp.lua), where all LSP
configurations located in runtime directory will be automatically loaded and
enabled on `FileType` event.

### DAP

Like LSP, debug adapters are installed manually or via system package manager.

1. [Installation](#dap-installation): install the debug adapter
2. [Configuration](#dap-configuration): configs for each language so that
   [lua/minimal/pack/specs/opt/nvim-dap.lua](lua/minimal/pack/specs/opt/nvim-dap.lua) knows how to launch
   a debug session for each filetype
3. [Activation](#dap-activation): use debug adapter to debug source files

For more information about DAP installation and configuration, see
[nvim-dap wiki](https://codeberg.org/mfussenegger/nvim-dap/wiki/Debug-Adapter-installation).

#### DAP Installation

Install the following debug adapters manually:

- Bash:

  Go to [vscode-bash-debug release page](https://github.com/rogalmic/vscode-bash-debug/releases),
  download the latest release (`bash-debug-x.x.x.vsix`), extract
  (change the extension from `.vsix` to `.zip` then unzip it) the contents
  to a new directory `vscode-bash-debug/` and put it under stdpath `data`
  (see `:h stdpath`).

  Make sure `node` is executable.

- C/C++: install [CodeLLDB](https://github.com/vadimcn/codelldb).

  Example for ArchLinux users:

  ```sh
  yay -S codelldb     # Install from AUR
  ```

- Python: install [DebugPy](https://github.com/microsoft/debugpy)

  Example for ArchLinux users:

  ```sh
  sudo pacman -S python-debugpy
  ```

  or

  ```sh
  pip install --local debugpy # Install to user's home directory
  ```

  or in a virtual env:

  ```sh
  pip install debugpy
  ```

- Go: install [Delve](https://github.com/go-delve/delve)

#### DAP Configuration

Configuration for each filetypes: [lua/minimal/pack/res/nvim-dap/dap](lua/minimal/pack/res/nvim-dap/dap).

#### DAP Activation

Press `<Leader>Gb`/`<F9>` to set a breakpoint and `<Leader>Gc`/`<F5>` to start
or continue a debug session.

### Formatter

- Bash: install [Shfmt](https://github.com/mvdan/sh)\*
- C/C++: install [Clang](https://clang.llvm.org/) to use `clang-format`
- Lua: install [StyLua](https://github.com/JohnnyMorganz/StyLua)\*
- Rust: install [Rust](https://www.rust-lang.org/tools/install) to use `rustfmt`
- Python: install [Black](https://github.com/psf/black)\*
- LaTeX: install [texlive-core](http://tug.org/texlive/) to use `latexindent`

<sub>\*Need [EFM Language Server](https://github.com/mattn/efm-langserver) to work with `vim.lsp.buf.format()`</sub>

## Installation

1. Make sure you have required dependencies installed.

2. Clone this repo to your config directory

   ```sh
   git clone https://github.com/Bekaboo/dot.git bkb_dot && cp -r bkb_dot/.config/nvim ~/.config/nvim.macro
   ```

3. Open neovim using

   ```sh
   NVIM_APPNAME=nvim.macro nvim
   ```

   On first installation, neovim will prompt you to decide whether to install
   third-party plugins, press `y` to install, `n` to skip, `never` to skip and
   disable the prompt in the future (aka "do not ask again").

   The suggestion is to use `n` to skip installing plugins on first launch,
   and see if everything works OK under a bare minimum setup. Depending on
   your needs, you can choose whether to install third-party plugins later
   using `y`/`yes` or `never` on the second launch.

   **Some notes about third-party plugins**

   Installing third-party plugins is known to cause issues in some cases,
   including:

   1. Partially cloned plugins and missing dependencies due to slow network
      connection
   2. Building failure especially for plugins like [telescope-fzf-native.nvim](https://github.com/nvim-telescope/telescope-fzf-native.nvim)
      and [markdown-preview.nvim](https://github.com/iamcco/markdown-preview.nvim) due to missing building dependencies or slow
      installation process
   3. Treesitter plugins can easily cause issues if you are on a different
      nvim version, check [nvim-version.txt](nvim-version.txt) for the version of nvim targeted by
      this config

   To avoid these issues,

   1. Ensure you have a fast network before installing third-party plugins
   2. If the building process failed, go to corresponding project directory
      under `g:package_path` and manually run the build command from there.
      The build commands are declared in module specification files under
      [lua/minimal/plugins](lua/minimal/plugins)
   3. Ensure you are on the same version of nvim as specified in
      [nvim-version.txt](nvim-version.txt) if you encounter any issue related to treesitter

4. After entering neovim, Run `:checkhealth` to check potential dependency
   issues.

5. Enjoy!

## Troubleshooting

If you encounter any issue, please try the following steps:

1. Run `:checkhealth` to check potential dependency issues
2. Check `:version` to make sure you are on the same (of above) version of
   neovim as specified in [nvim-version.txt](nvim-version.txt)
3. Try removing the following paths then restart neovim:
   - `:echo stdpath('cache')`
   - `:echo stdpath('state')`
   - `:echo stdpath('data')`
4. If still not working, please open an issue and I will be happy to help

## Performance

Use the following steps to generate a flamegraph to troubleshoot performance
issues, e.g. laggy when typing or scrolling (requires
[FlameGraphs](https://www.brendangregg.com/flamegraphs.html) to be installed):

1. Inside neovim, run `:lua require('jit.p').start('10,i1,s,m0,G', '/tmp/nvim-profile.log')`
2. Reproduce the performance issue
3. `:lua require('jit.p').stop()`
4. `:qa!`
5. `flamegraph.pl /tmp/nvim-profile.log > /tmp/nvim-profile-flamegraph.svg && firefox /tmp/nvim-profile-flamegraph.svg`

### Big Files

Customize how neovim determines large files by adjusting these settings:

- `vim.g.bigfile_max_lines`
  - Default: `32768`
  - Buffers with number of lines exceeding this will be flagged as big file
- `vim.g.bigfile_max_size`
  - Default: `1048576` (bytes)
  - Buffers with corresponding file size exceeding this will be flagged as
    big file

When a file is flagged as a big file (`vim.b.bigfile` is set), certain features
will be disabled to improve performance.

## Uninstallation

You can uninstall this config completely by simply removing the following
paths:

- `:echo stdpath('config')`
- `:echo stdpath('cache')`
- `:echo stdpath('state')`
- `:echo stdpath('data')`

## Config Structure

```
.
├── colors                      # colorschemes
├── plugin                      # custom plugins
├── ftplugin                    # custom filetype plugins
├── init.lua                    # entry of config
├── lua
│   ├── core                    # files under this folder is required by 'init.lua'
│   │   ├── autocmds.lua
│   │   ├── opts.lua            # options and general settings
│   │   ├── keymaps.lua
│   │   └── pack.lua            # load and manage 3rd-party plugin specs with `vim.pack`
│   ├── pack                    # 3rd-party plugin specs and configs
│   │   ├── specs               # specs for installing and configuring plugins, see `vim.pack.Spec`
│   │   └── res                 # dynamically loaded resources
│   ├── plugin                  # the actual implementation of custom lua plugins
│   └── utils
└── syntax                      # syntax files
```

## Tweaking this Configuration

### Installing New Plugins

To install plugin `foo`, just create a new file `foo.lua` under
[`lua/minimal/pack/specs/opt`](lua/minimal/pack/specs/opt) or
[`lua/minimal/pack/specs/start`](lua/minimal/pack/specs/start).

- Plugins specs under [`lua/minimal/pack/specs/start`](lua/minimal/pack/specs/start) will be
  required immediately on startup
- Plugins specs under [`lua/minimal/pack/specs/opt`](lua/minimal/pack/specs/opt) will be
  required after a short time after `UIEnter`, unless a file is provided to
  nvim in cmdline

Notice that the `start` and `opt` directories only controls when a plugin spec
is required and manged by `vim.pack`, this is different from plugin's actual
loading time. A plugin can be managed on startup but lazy-loaded, see
[`lua/minimal/utils/load.lua`](lua/minimal/utils/load.lua) and
[`lua/minimal/utils/pack.lua`](lua/minimal/utils/pack.lua).

E.g.

`lua/minimal/pack/specs/start/foo.lua`:

```lua
return {
  src = 'https://github.com/bar/foo',
  version = ...,
  data = {
     ...
  },
}
```

### General Settings and Options

See [lua/minimal/core/opts.lua](lua/minimal/core/opts.lua).

### Environment Variables

- `$NVIM_NO3RD`: disable third-party plugins if set
- `$NVIM_NF`: enable nerd font icons if set
- `$DOT_DIR`: path to the bare repo for dotfiles, e.g. `$HOME/.dot`, used in
  [gitsigns.nvim config](lua/minimal/pack/specs/opt/gitsigns.lua) and
  [vim-fugitive config](lua/minimal/pack/specs/opt/vim-fugitive.lua) to fallback to
  the dotfiles bare repo when current buffer does not correspond to a file in a
  regular git repo.

### Keymaps

See [lua/minimal/core/keymaps.lua](lua/minimal/core/keymaps.lua), or see [module config files](lua/minimal/pack/specs) for
corresponding plugin keymaps.

### Colorschemes

`ink` is rendered from the active Magi palette by the theme pipeline, so it
follows the system light/dark tone. `default` is the plain fallback.

Neovim is configured to restore the previous background and colorscheme
settings on startup, so there is no need to set them up in the config file
explicitly.

To disable the auto-restore feature, remove the `minimal.colorscheme_restore` augroup
in [lua/minimal/core/autocmds.lua](lua/minimal/core/autocmds.lua).

To tweak the fallback, edit [colors/default.lua](colors/default.lua).

### Auto Commands

See [lua/minimal/core/autocmds.lua](lua/minimal/core/autocmds.lua).

### LSP Server Configurations

See

- [lua/minimal/plugin/lsp.lua](lua/minimal/plugin/lsp.lua) for custom lsp setups
- [after/lsp](after/lsp) for configs for each language server
- `lsp.lua` files under [after/ftplugin](after/ftplugin) for language servers
  enabled for each filetype

### DAP Configurations

See

- [lua/minimal/pack/specs/opt/nvim-dap.lua](lua/minimal/pack/specs/opt/nvim-dap.lua)
- [lua/minimal/pack/res/nvim-dap/dap](lua/minimal/pack/res/nvim-dap/dap)
- [lua/minimal/pack/specs/opt/nvim-dap-ui.lua](lua/minimal/pack/specs/opt/nvim-dap-ui.lua).

### Snippets

This configuration use [LuaSnip](https://github.com/L3MON4D3/LuaSnip) as the
snippet engine, custom snippets for different filetypes are defined under
[lua/minimal/pack/res/luasnip/snippets](lua/minimal/pack/res/luasnip/snippets).

### Enabling VSCode Integration

VSCode integration takes advantages of the modular design, allowing to use
a different set of plugins when neovim is launched by VSCode, relevant code is
in [autoload/plugin/vscode.vim](autoload/plugin/vscode.vim) and
[lua/minimal/core/pack.lua](lua/minimal/core/pack.lua).

To make VSCode integration work, please install [VSCode-Neovim](https://github.com/vscode-neovim/vscode-neovim) in VSCode
and configure it correctly.

After setting up VSCode-Neovim, re-enter VSCode, open a random file
and it should work out of the box.

## Appendix

### Showcases

- File manager using [oil.nvim](https://github.com/stevearc/oil.nvim)<br>
  <img src="https://github.com/Bekaboo/nvim/assets/76579810/26bb146f-7637-4f68-acd7-baecc08f1eaf" width=75%>

- DAP support powered by [nvim-dap](https://github.com/mfussenegger/nvim-dap) and [nvim-dap-ui](https://github.com/rcarriga/nvim-dap-ui)<br>
  <img src="https://github.com/Bekaboo/nvim/assets/76579810/f6c7e6ce-283b-43d7-8bc3-e8b24513a03b" width=75%>

- Jupyter Notebook integration using [jupytext](lua/minimal/plugin/jupytext.lua) and [molten-nvim](https://github.com/benlubas/molten-nvim)<br>
  <img src="https://github.com/Bekaboo/nvim/assets/76579810/ce212348-8b89-4a03-a222-ab74f0338a7d" width=75%>

- Winbar with IDE-like drop-down menus using [dropbar.nvim](https://github.com/Bekaboo/dropbar.nvim)<br>
  <img src="https://github.com/Bekaboo/nvim/assets/76579810/247401a9-6127-4d73-bb21-ceb847d8f7b9" width=75%>

- LSP hover & completion thanks to neovim builtin LSP client and [nvim-cmp](https://github.com/hrsh7th/nvim-cmp)<br>
  <img src="https://github.com/Bekaboo/nvim/assets/76579810/13589137-b5c7-4104-810c-f8cdc56f9d1b" width=75%>
  <img src="https://github.com/Bekaboo/nvim/assets/76579810/60c5b599-4191-494d-ad83-1ca7a84eab17" width=75%>

- Git integration: [fugitive](https://github.com/tpope/vim-fugitive) and [gitsigns.nvim](https://github.com/tpope/vim-fugitive)<br>
  <img src="https://github.com/Bekaboo/nvim/assets/76579810/a5e0a41d-4e85-4bfc-a39d-cc7b76abedcf" width=75%>
  <img src="https://github.com/Bekaboo/nvim/assets/76579810/73da4ee1-8f6c-440a-9eb9-0bcf3bc8e3ea" width=75%>

### Default Plugins of Choice

#### Third Party Plugins

See [`nvim-pack-lock.json`](nvim-pack-lock.json).

#### Builtin Plugins

- [colorcolumn](lua/minimal/plugin/colorcolumn.lua)
  - Shows color column dynamically based on current line width
  - Released as [deadcolumn.nvim](https://github.com/Bekaboo/deadcolumn.nvim)
- [expandtab](lua/minimal/plugin/expandtab.lua)
  - Always use spaces for alignment, even if `'expandtab'` is not set, see
    `:h 'tabstop'` point 5
- [im](lua/minimal/plugin/im.lua)
  - Switches and restores input method state in each buffer asynchronously
- [jupytext](lua/minimal/plugin/jupytext.lua)
  - Edits jupyter notebook like markdown files
  - Writes into jupyter notebook asynchronously, which gives a smoother
    experience than [jupytext.vim](https://github.com/goerz/jupytext)
- [intro](lua/minimal/plugin/intro.lua)
  - Shows a custom intro message on startup
- [lsp-commands](lua/minimal/plugin/lsp-commands.lua)
  - Sets up LSP and diagnostic commands `:LspXXX` and `:DiagnosticXXX`
- [readline](lua/minimal/plugin/readline.lua)
  - Readline-like keybindings in insert and command mode
- [statuscolumn](lua/minimal/plugin/statuscolumn.lua)
  - Custom statuscolumn, with git signs on the right of line numbers
- [statusline](lua/minimal/plugin/statusline.lua)
  - Custom statusline inspired by [nano-emacs](https://github.com/rougier/nano-emacs)
- [tabline](lua/minimal/plugin/tabline.lua)
  - Simple tabline that shows the current working directory of each tab
  - Use `:[count]TabRename [name]` to rename tabs
- [tabout](lua/minimal/plugin/tabout.lua)
  - Tab out and in with `<Tab>` and `<S-Tab>`
- [term](lua/minimal/plugin/term.lua)
  - Some nice setup for terminal buffers
- [tmux](lua/minimal/plugin/tmux.lua)
  - Integration with tmux, provides unified keymaps for navigation, resizing,
    and many other window operations
- [vscode](autoload/plugin/vscode.vim)
  - Integration with [VSCode-Neovim](https://github.com/vscode-neovim/vscode-neovim)
- [winbar](lua/minimal/plugin/winbar)
  - A winbar with drop-down menus and multiple backends
  - Released as [dropbar.nvim](https://github.com/Bekaboo/dropbar.nvim)
- [markdown-title](after/ftplugin/markdown/title.lua)
  - Automatically capitalize the first letter of each word in markdown titles
  - Use `:MarkdownAutoFormatTitle enable/disable` to enable or disable this
    feature
- [markdown-codeblock](after/ftplugin/markdown/codeblock.lua)
  - Add shadings to markdown code blocks
- [z](lua/minimal/plugin/z.lua)
  - Jump between frequently visited directories with `:Z` command using
    [z.lua](https://github.com/skywind3000/z.lua),
    [z.fish](https://github.com/jethrokuan/z), or
    [zoxide](https://https://github.com/ajeetdsouza/zoxide)
- [addasync](lua/minimal/plugin/addasync.lua)
  - Automatically add `async` to python/javascript/typescript functions
    containing `await`
- [session](lua/minimal/plugin/session.lua)
  - Automatically load (disabled), save, and remove sessions for projects
  - Use `Session...` commands to manipulate sessions
- [trans](lua/minimal/plugin/trans.lua)
  - Provides `:Translate` command to open a popup to translate selected text
  - Requires script [`~/.bin/trans`](../../.bin/trans) in `$PATH`

Like many vim builtin plugins, these plugins can be disabled by setting the
`g:loaded_...` flag before loading them.

### Startuptime

- Neovim Version:

  ```
  NVIM v0.10.4
  Build type: RelWithDebInfo
  LuaJIT 2.1.1731601260
  Run "nvim -V1 -v" for more info
  ```

- Config Commit: `4ba45170`

- System: Arch Linux 6.12.10

- Machine: ThinkPad X1 Nano Gen 1

- Startup time with `--clean`:

  ```sh
  hyperfine -Nw10 'nvim --clean +q'
  ```

  ```
  Benchmark 1: nvim --clean +q
    Time (mean ± σ):       7.2 ms ±   1.0 ms    [User: 5.0 ms, System: 2.1 ms]
    Range (min … max):     6.0 ms …  12.5 ms    440 runs
  ```

- Startup time with this config:

  ```sh
  hyperfine -Nw10 'nvim +q'
  ```

  ```
  Benchmark 1: nvim +q
    Time (mean ± σ):       8.8 ms ±   1.1 ms    [User: 6.2 ms, System: 2.4 ms]
    Range (min … max):     7.4 ms …  14.2 ms    362 runs
  ```

  <details>
      <summary>startuptime log</summary>

  ```
  --- Startup times for process: Primary/TUI ---

  times in msec
   clock   self+sourced   self:  sourced script
   clock   elapsed:              other lines

  000.000  000.000: --- NVIM STARTING ---
  000.088  000.087: event init
  000.150  000.062: early init
  000.182  000.033: locale set
  000.217  000.034: init first window
  000.435  000.218: inits 1
  000.439  000.004: window checked
  000.441  000.002: parsing arguments
  000.812  000.028  000.028: require('vim.shared')
  000.869  000.029  000.029: require('vim.inspect')
  000.925  000.048  000.048: require('vim._options')
  000.927  000.113  000.036: require('vim._editor')
  000.928  000.162  000.022: require('vim._init_packages')
  000.930  000.327: init lua interpreter
  001.322  000.392: --- NVIM STARTED ---

  --- Startup times for process: Embedded ---

  times in msec
   clock   self+sourced   self:  sourced script
   clock   elapsed:              other lines

  000.000  000.000: --- NVIM STARTING ---
  000.076  000.075: event init
  000.129  000.053: early init
  000.156  000.027: locale set
  000.186  000.030: init first window
  000.386  000.200: inits 1
  000.393  000.007: window checked
  000.394  000.001: parsing arguments
  000.734  000.025  000.025: require('vim.shared')
  000.792  000.028  000.028: require('vim.inspect')
  000.831  000.030  000.030: require('vim._options')
  000.832  000.096  000.038: require('vim._editor')
  000.833  000.140  000.019: require('vim._init_packages')
  000.834  000.300: init lua interpreter
  000.877  000.042: expanding arguments
  000.889  000.012: inits 2
  001.106  000.217: init highlight
  001.107  000.001: waiting for UI
  001.221  000.114: done waiting for UI
  001.233  000.012: clear screen
  001.282  000.005  000.005: require('vim.keymap')
  001.704  000.469  000.464: require('vim._defaults')
  001.706  000.004: init default mappings & autocommands
  001.968  000.034  000.034: sourcing /usr/share/nvim/runtime/ftplugin.vim
  002.021  000.032  000.032: sourcing /usr/share/nvim/runtime/indent.vim
  002.100  000.047  000.047: sourcing /usr/share/nvim/archlinux.lua
  002.103  000.061  000.013: sourcing /etc/xdg/nvim/sysinit.vim
  002.192  000.032  000.032: require('vim.fs')
  002.455  000.258  000.258: require('vim.uri')
  002.465  000.326  000.036: require('vim.loader')
  002.879  000.404  000.404: require('core.opts')
  002.993  000.112  000.112: require('core.keymaps')
  003.184  000.189  000.189: require('core.autocmds')
  004.016  000.116  000.116: require('vim.ui')
  004.036  000.851  000.735: require('core.modules')
  004.037  001.910  000.028: sourcing /home/zeng/.config/nvim/init.lua
  004.042  000.299: sourcing vimrc file(s)
  004.268  000.032  000.032: sourcing /home/zeng/.config/nvim/filetype.lua
  004.436  000.021  000.021: sourcing /usr/share/vim/vimfiles/ftdetect/meson.vim
  004.456  000.172  000.152: sourcing /usr/share/nvim/runtime/filetype.lua
  004.567  000.051  000.051: sourcing /usr/share/nvim/runtime/syntax/synload.vim
  004.648  000.160  000.109: sourcing /usr/share/nvim/runtime/syntax/syntax.vim
  005.039  000.268  000.268: sourcing /home/zeng/.config/nvim/plugin/_load.lua
  005.161  000.108  000.108: sourcing /home/zeng/.config/nvim/plugin/intro.lua
  005.373  000.016  000.016: sourcing /usr/share/nvim/runtime/plugin/gzip.vim
  005.390  000.007  000.007: sourcing /usr/share/nvim/runtime/plugin/matchit.vim
  005.495  000.087  000.087: sourcing /usr/share/nvim/runtime/plugin/matchparen.vim
  005.513  000.008  000.008: sourcing /usr/share/nvim/runtime/plugin/netrwPlugin.vim
  005.525  000.003  000.003: sourcing /usr/share/nvim/runtime/plugin/rplugin.vim
  005.583  000.038  000.038: sourcing /usr/share/nvim/runtime/plugin/shada.vim
  005.615  000.006  000.006: sourcing /usr/share/nvim/runtime/plugin/spellfile.vim
  005.633  000.007  000.007: sourcing /usr/share/nvim/runtime/plugin/tarPlugin.vim
  005.648  000.005  000.005: sourcing /usr/share/nvim/runtime/plugin/tutor.vim
  005.666  000.009  000.009: sourcing /usr/share/nvim/runtime/plugin/zipPlugin.vim
  005.716  000.041  000.041: sourcing /usr/share/nvim/runtime/plugin/editorconfig.lua
  005.788  000.061  000.061: sourcing /usr/share/nvim/runtime/plugin/man.lua
  005.875  000.075  000.075: sourcing /usr/share/nvim/runtime/plugin/osc52.lua
  005.915  000.027  000.027: sourcing /usr/share/nvim/runtime/plugin/tohtml.lua
  005.993  000.023  000.023: sourcing /usr/share/vim/vimfiles/plugin/black.vim
  006.010  000.008  000.008: sourcing /usr/share/vim/vimfiles/plugin/fzf.vim
  006.024  000.821: loading rtp plugins
  006.096  000.071: loading packages
  006.101  000.005: loading after plugins
  006.109  000.008: inits 3
  006.158  000.049: opening buffers
  006.186  000.005  000.005: require('vim.F')
  006.189  000.026: BufEnter autocommands
  006.190  000.001: editing files in windows
  006.277  000.024  000.024: require('utils')
  006.278  000.071  000.047: require('utils.json')
  006.311  000.027  000.027: require('utils.fs')
  008.283  000.898  000.898: sourcing /home/zeng/.config/nvim/colors/sonokai.lua
  008.389  000.085  000.085: require('utils.hl')
  008.439  001.169: VimEnter autocommands
  008.853  000.017  000.017: require('ffi')
  008.861  000.263  000.246: require('lazy.stats')
  009.132  000.256  000.256: require('lazy.core.util')
  009.318  000.061  000.061: require('vim.highlight')
  009.427  000.408: UIEnter autocommands
  009.429  000.002: before starting main loop
  009.610  000.057  000.057: require('plugin.statuscolumn')
  009.713  000.028  000.028: require('utils.stl')
  010.012  000.242  000.242: require('plugin.statusline')
  010.113  000.065  000.065: require('utils.git')
  010.158  000.037  000.037: require('vim._system')
  010.985  001.127: first screen update
  010.988  000.003: --- NVIM STARTED ---
  ```

  </details>
---
.PHONY: all
all: format-check lint test

.PHONY: format-check
format-check:
	stylua . --check

.PHONY: format
format:
	stylua .

.PHONY: lint
lint:
	luacheck -q .

# Tests live under `tests/`, split by what they cover:
#
#   tests/plugin     builtin plugins under `lua/my/plugin`
#   tests/utils      utility modules under `lua/my/utils`
#
# Third-party plugin tests and end-to-end tests go to `tests/thirdparty` and
# `tests/e2e` when they are introduced.
.PHONY: test
test:
	nvim --clean --headless -u tests/minimal_init.lua \
		+"PlenaryBustedDirectory tests { minimal_init = 'tests/minimal_init.lua' }" \
		+qa!

# Examples:
# test-file-plugin:winbar:bar (will run `tests/plugin/winbar/bar_spec.lua`)
# test-file-utils:str (will run `tests/utils/str_spec.lua`)
.PHONY: test-file-%
test-file-%:
	nvim --clean --headless -u tests/minimal_init.lua \
		+"lua require('plenary.busted').run('tests/$(subst :,/,$*)_spec.lua')" \
		+qa!


**Tool: shell**

**Input:**
```json
{
  "command": "cat flake.nix; echo ---; ls packages; for f in packages/*.nix; do echo \"== $f\"; head -80 \"$f\"; done"
}
```

# flake.nix --- the heart of my dotfiles
#
# Welcome to ground zero. Where the whole flake gets set up and all its modules
# are loaded.
{
  description = "A grossly incandescent nixos config.";

  inputs = {
    # Core dependecies
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    agenix.url = "github:ryantm/agenix";
    agenix.inputs.nixpkgs.follows = "nixpkgs";
    disko.url = "github:nix-community/disko";
    disko.inputs.nixpkgs.follows = "nixpkgs";

    # Extras (imported directly by modules/hosts that need them)
    # Nightly neovim for config/nvim (vim.pack + 0.13+ APIs). Used as a
    # package, not an overlay: as an overlay it can mismatch the bundled
    # tree-sitter vendor hash when our treesitter differs from its expected.
    neovim-nightly.url = "github:nix-community/neovim-nightly-overlay";
    neovim-nightly.inputs.nixpkgs.follows = "nixpkgs";
    nixos-hardware.url = "github:nixos/nixos-hardware";
    llm-agents.url = "github:numtide/llm-agents.nix";

    treefmt-nix.url = "github:numtide/treefmt-nix";
    treefmt-nix.inputs.nixpkgs.follows = "nixpkgs";
  };

  nixConfig = {
    extra-substituters = [
      "https://nix-community.cachix.org"
      "https://cache.numtide.com" # llm-agents
    ];
    extra-trusted-public-keys = [
      "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
      "niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g="
    ];
  };

  outputs = inputs:
    with import ./lib {inherit (inputs.nixpkgs) lib;};
      mkFlake inputs {
        systems = ["x86_64-linux"];

        hosts = mapHosts ./hosts;
        modules.default = import ./.;

        apps.install = mkApp "${inputs.self.packages.x86_64-linux.installer}/bin/install";
        devShells.default = import ./shell.nix;
        checks = mapModules ./test import;
        overlays = mapModules ./overlays import;
        packages = mapModules ./packages import;
        templates = import ./templates;
        treefmt = ./treefmt.nix;
      };
}
---
eden-nightly.nix
es-de.nix
fself.nix
installer.nix
iosevka-minimal
_janet.nix
judge.nix
magi.nix
pkg2zip.nix
psxtract.nix
rom-patcher.nix
theme-palettes.nix
== packages/eden-nightly.nix
# packages/eden-nightly.nix --- Eden, from upstream's nightly AppImage
#
# nixpkgs' eden is the last release (0.2.1, 2026-06), which predates the NCZ
# block decompressor, and master has since moved to SDL3 and grown a handful of
# in-house libraries nixpkgs doesn't carry. So: the AppImage, until a release
# catches up. It's a sharun bundle (own ld.so, own mesa, and it already knows
# about /run/opengl-driver), so it needs no FHS sandbox around it.
{
  lib,
  stdenvNoCC,
  fetchurl,
  makeWrapper,
  dwarfs,
  ...
}: let
  # From https://git.eden-emu.dev/eden-ci/nightly/releases. GitHub's
  # Eden-CI/Nightly has been DMCA'd since 2026-03.
  tag = "v1795491592.b5d668560b";
  rev = lib.last (lib.splitString "." tag);

  # REVIEW: Six libarchive-format tests abort on nixpkgs d4f25a3, and nothing
  #   caches the result. Drop once pkgs.dwarfs builds on its own.
  dwarfs' = dwarfs.overrideAttrs (o: {
    env =
      o.env
      // {
        GTEST_FILTER = o.env.GTEST_FILTER + ":dwarfs/dwarfsextract_format_test.basic/*";
      };
  });
in
  stdenvNoCC.mkDerivation {
    pname = "eden-nightly";
    version = "0.2.1-unstable-2026-11-24";

    src = fetchurl {
      url = "https://nightly.eden-emu.dev/${tag}/Eden-Linux-${rev}-amd64-gcc-standard.AppImage";
      hash = "sha256-nu45TJU2mL5tnsSvAnz3aW0YetBKiEVXGDlvq5PdNc8=";
    };

    nativeBuildInputs = [makeWrapper dwarfs'];
    dontUnpack = true;
    # Everything in there is prebuilt against the ld.so beside it. Hands off.
    dontFixup = true;

    # The payload is DwarFS, not squashfs, so appimageTools can't open it. And
    # bin/eden rather than AppRun: that one only adds a self-updater and a pile
    # of Debian driver triage on top.
    installPhase = ''
      app=$out/opt/eden
      mkdir -p $app
      dwarfsextract -i $src -O auto -o $app
      for bin in eden eden-cli; do
        makeWrapper $app/bin/$bin $out/bin/$bin
      done
      install -Dm444 $app/dev.eden_emu.eden.desktop -t $out/share/applications
      install -Dm444 $app/dev.eden_emu.eden.svg -t $out/share/icons/hicolor/scalable/apps
      # The AppImage ships no udev rules. This is all of master's
      # dist/72-eden-input.rules.
      mkdir -p $out/lib/udev/rules.d
      echo 'KERNEL=="hidraw*", SUBSYSTEM=="hidraw", ENV{ID_INPUT_JOYSTICK}=="1", MODE="0660", TAG+="uaccess"' \
        > $out/lib/udev/rules.d/72-eden-input.rules
    '';

    meta = {
      description = "Switch 1 emulator derived from Yuzu and Sudachi (nightly build)";
      homepage = "https://eden-emu.dev/";
      license = lib.licenses.gpl3Plus;
      sourceProvenance = [lib.sourceTypes.binaryNativeCode];
      platforms = ["x86_64-linux"];
      mainProgram = "eden";
    };
  }
== packages/es-de.nix
# packages/es-de.nix --- ES-DE, from upstream's AppImage
#
# nixpkgs dropped es-de in 2025-10 over FreeImage CVEs. The AppImage bundles
# fixes for those and everything else it needs, so use that. The sandbox it runs
# in binds every top-level dir but /nix, which is how /media reaches it.
{
  lib,
  appimageTools,
  fetchurl,
  ...
}:
appimageTools.wrapType2 rec {
  pname = "es-de";
  version = "3.5.0";

  src = fetchurl {
    url = "https://gitlab.com/api/v4/projects/es-de%2Femulationstation-de/packages/generic/ES-DE_Stable/${version}/ES-DE_x64.AppImage";
    hash = "sha256-q8KZmhI4X4V3W9P5hvqJHHa2nfN5H3wS5MeDzzw2MPU=";
  };

  extraInstallCommands = let
    contents = appimageTools.extract {inherit pname version src;};
  in ''
    install -Dm444 ${contents}/org.es_de.frontend.desktop -t $out/share/applications
    install -Dm444 ${contents}/org.es_de.frontend.svg -t $out/share/icons/hicolor/scalable/apps
  '';

  meta = {
    description = "Frontend for browsing and launching games from emulators";
    homepage = "https://es-de.org/";
    license = lib.licenses.mit;
    platforms = ["x86_64-linux"];
    mainProgram = "es-de";
  };
}
== packages/fself.nix
# packages/fself.nix --- wrap an ELF in a fake (unsigned, unencrypted) PS3 SELF
#
# Not in nixpkgs. One small tool out of PSL1GHT, the homebrew SDK; the rest of
# it wants a PPU cross toolchain I have no use for. bin/to-iso needs it because
# RPCS3 decides whether an iso is decrypted by looking for a SELF header on
# EBOOT.BIN, so a bare ELF there reads as "encrypted, and you have no key".
{
  lib,
  stdenv,
  fetchFromGitHub,
  zlib,
  ...
}:
stdenv.mkDerivation {
  pname = "fself";
  version = "0-unstable-2026-11-04";

  src = fetchFromGitHub {
    owner = "ps3dev";
    repo = "PSL1GHT";
    rev = "dd4e8c9be744e3273d665c393fa6d97a87402e2e";
    hash = "sha256-E9zepSx6ZnsNfsi8fUVaPwz1T2tu9Z+1QI0S5Kp5JzM=";
  };

  sourceRoot = "source/tools/fself";
  buildInputs = [zlib];
  enableParallelBuilding = true;

  installPhase = "install -Dm755 fself $out/bin/fself";

  meta = {
    description = "Wraps a PS3 ELF in a fake SELF";
    homepage = "https://github.com/ps3dev/PSL1GHT";
    license = lib.licenses.mit;
    mainProgram = "fself";
  };
}
== packages/installer.nix
# packages/installer.nix -- the installer behind `nix run .#install`
#
# Ships install.zsh (at the repo root) with the tools it needs on a stock
# installer ISO, where neither zsh nor git are guaranteed to be around. A
# hand-written wrapper (rather than wrapProgram) so $0 still points at the
# real script, whose header comment is its own --help text.
{
  lib,
  stdenvNoCC,
  zsh,
  git,
  disko,
  nixos-install-tools,
  util-linux,
  e2fsprogs,
  dosfstools,
  whois,
  # mkpasswd
  nix,
  coreutils,
  gawk,
  gnused,
  gnugrep,
  ...
}: let
  deps = [
    zsh
    git
    disko
    nixos-install-tools
    util-linux
    e2fsprogs
    dosfstools
    whois
    nix
    coreutils
    gawk
    gnused
    gnugrep
  ];
in
  stdenvNoCC.mkDerivation {
    name = "magi-installer";
    src = ../install.zsh;
    dontUnpack = true;
    installPhase = ''
      runHook preInstall
      install -Dm755 "$src" "$out/share/install/install.zsh"
      mkdir -p "$out/bin"
      cat >"$out/bin/install" <<EOF
      #!${stdenvNoCC.shell}
      export PATH="${lib.makeBinPath deps}:\$PATH"
      exec ${lib.getExe zsh} "$out/share/install/install.zsh" "\$@"
      EOF
      chmod 755 "$out/bin/install"
      runHook postInstall
    '';
    meta = with lib; {
      description = "Guided installer for this flake (disko + host scaffolding)";
      mainProgram = "install";
      platforms = ["x86_64-linux"];
    };
  }
== packages/_janet.nix
# packages/_janet.nix -- the machinery behind magi
#
# magi, judge and the dev shell all build against the same janet tree, so the
# pins and the builder live here rather than three times over. The '_' prefix
# keeps this file out of mapModules' sweep (see lib/modules.nix); it is not a
# package.
{
  lib,
  stdenv,
  runCommand,
  fetchFromGitHub,
  janet,
  jpm,
  gcc,
}:
with lib; let
  # The janet libraries magi and everything it dispatches to need. Order matters:
  # janet-sh declares posix-spawn as a dependency.
  janetDeps = [
    (fetchFromGitHub {
      owner = "andrewchambers";
      repo = "janet-posix-spawn";
      rev = "3e68f493a6c3b8ed5c333750e33a11ea1a3d00f7";
      hash = "sha256-+Xr7Z0ETQi/ofLRBcTcGv6KtTk04V7/Chfg/IZNB7zY=";
    })
    (fetchFromGitHub {
      owner = "andrewchambers";
      repo = "janet-sh";
      rev = "221bcc869bf998186d3c56a388c8313060bfd730";
      hash = "sha256-pqpEs/qfHe/e2ywSuqzWZhfw/YHZNkTsKHZHoaoVTc4=";
    })
    (fetchFromGitHub {
      owner = "janet-lang";
      repo = "spork";
      rev = "ff672b677b52c995f39b50c5f2114f79bd4e601c";
      hash = "sha256-DnsEL478BKTviCTP2N9OgrexMvbWrwpXMrIvOiWBGbM=";
    })
  ];

  jpmInstall = deps: ''
    for dep in ${escapeShellArgs deps}; do
      # jpm builds in-tree, and a store path is read-only.
      cp -r --no-preserve=mode,ownership "$dep" dep
      (cd dep && jpm install --offline --tree="$JANET_TREE")
      rm -rf dep
    done
  '';

  # Split out so the dependencies build once instead of once per binary (72s ->
  # 7s incremental). Don't inline it back.
  janetTree = stdenv.mkDerivation {
    pname = "magi-janet-tree";
    version = "0";

    dontUnpack = true;
    dontConfigure = true;
    nativeBuildInputs = [
      janet
      jpm
      gcc
    ];

    buildPhase = ''
      runHook preBuild

      export JANET_TREE="$NIX_BUILD_TOP/tree"
      export JANET_PATH="$JANET_TREE/lib"
      export JANET_BINPATH="$JANET_TREE/bin"
      export JANET_BUILDPATH="$NIX_BUILD_TOP/build"
      mkdir -p "$JANET_PATH" "$JANET_BINPATH" "$JANET_BUILDPATH"

      ${jpmInstall janetDeps}
      runHook postBuild
    '';

    installPhase = ''
      runHook preInstall
      cp -r "$JANET_TREE" $out
      runHook postInstall
    '';
== packages/judge.nix
# packages/judge.nix -- the test runner behind `magi test magi`
{callPackage, ...}:
(callPackage ./_janet.nix {}).judge
== packages/magi.nix
# packages/magi.nix -- the MagiOS CLI
{callPackage, ...}: let
  janet = callPackage ./_janet.nix {};
in
  janet.mkJanetBin {
    name = "magi";
    description = "A control center for my dotfiles";
    # modules/magi.nix puts this on JANET_PATH, for the janet scripts magi
    # dispatches to but doesn't compile in.
    passthru = {inherit (janet) janetLibs;};
  }
== packages/pkg2zip.nix
# packages/pkg2zip.nix --- unpack PSN pkgs (Vita, PSP, PSone Classics)
#
# Not in nixpkgs. Uses lusid1's fork (still maintained), which includes
# rif2zrif, which turns work.bin into the zRIF string pkg2zip wants for Vita
# games.
{
  lib,
  stdenv,
  fetchFromGitHub,
  python3,
  ...
}:
stdenv.mkDerivation {
  pname = "pkg2zip";
  version = "2.6-unstable-2026-08-04";

  src = fetchFromGitHub {
    owner = "lusid1";
    repo = "pkg2zip";
    rev = "6ee3df57eef2521ff38542a70500794937974180";
    hash = "sha256-Us9JPNSh6Pl6Ivv1120oyzr+kkvsmY1bv7G1WTOg22c=";
  };

  buildInputs = [python3];
  enableParallelBuilding = true;

  installPhase = ''
    install -Dm755 pkg2zip $out/bin/pkg2zip
    install -Dm755 rif2zrif.py $out/bin/rif2zrif
  '';

  meta = {
    description = "Decrypts PS Vita, PSP and PSX pkgs, into a zip or onto disk";
    homepage = "https://github.com/lusid1/pkg2zip";
    license = lib.licenses.unlicense;
    mainProgram = "pkg2zip";
  };
}
== packages/psxtract.nix
# packages/psxtract.nix --- PSone Classics (EBOOT.PBP) back into bin/cue
#
# For rebuilding CD tracks in PS1 pkg files.
{
  lib,
  pkgsCross,
  fetchFromGitHub,
  python3,
  writeShellScriptBin,
  wineWow64Packages,
  ...
}: let
  exe = pkgsCross.mingw32.stdenv.mkDerivation {
    pname = "psxtract-2";
    version = "0-unstable-2026-07-05";

    src = fetchFromGitHub {
      owner = "has207";
      repo = "psxtract-2";
      rev = "4691fc405698d53927df6e4f59c3e9b113c13706";
      hash = "sha256-pZbYHMPoOjLf8qubIWZ5+OQP44wU6+qMmDcGBRCHuMY=";
    };

    nativeBuildInputs = [python3];
    enableParallelBuilding = true;
    installPhase = "install -Dm755 psxtract.exe $out/bin/psxtract.exe";
  };
in
  (writeShellScriptBin "psxtract" ''
    # Its own prefix, so it can't trip over (or leave anything in) mine. And no
    # display: it's a GUI-subsystem exe that only stays on the console if it has
    # arguments, and I'd rather it die than open a window from a script.
    export WINEPREFIX="''${XDG_CACHE_HOME:-$HOME/.cache}/psxtract"
    export WINEDEBUG=-all
    export WINEDLLOVERRIDES="winemenubuilder.exe=d;mscoree=d;mshtml=d"
    unset DISPLAY WAYLAND_DISPLAY
    exec ${wineWow64Packages.stable}/bin/wine ${exe}/bin/psxtract.exe "$@"
  '')
  // {
    meta = {
      description = "Decrypts PSone Classics from PSN into bin/cue";
      homepage = "https://github.com/has207/psxtract-2";
      license = lib.licenses.gpl3Only;
      platforms = ["x86_64-linux"];
      mainProgram = "psxtract";
    };
  }
== packages/rom-patcher.nix
# packages/rom-patcher.nix --- apply ips, bps, ups, ppf, aps, rup, bdf patches
#
# RomPatcher.js is what RomM uses to apply patches.
{
  lib,
  stdenvNoCC,
  fetchFromGitHub,
  nodejs,
  ...
}:
stdenvNoCC.mkDerivation {
  pname = "rom-patcher";
  version = "3.0.0-unstable-2026-10-21";

  src = fetchFromGitHub {
    owner = "marcrobledo";
    repo = "RomPatcher.js";
    rev = "4f17297cd1dc0835a0b0747497fa15f5f63f1623";
    hash = "sha256-qIkAeiNSeudMW7gaG1kU1iDrFYGVBGL456xO5AqChOU=";
  };

  buildInputs = [nodejs];
  dontBuild = true;

  installPhase = ''
    mkdir -p $out/lib $out/bin
    cp -r rom-patcher-js $out/lib/
    cat > $out/bin/rom-patcher <<EOF
    #!/usr/bin/env node
    const RomPatcher = require('$out/lib/rom-patcher-js/RomPatcher');
    const [rom, patch, out] = process.argv.slice(2);
    if (!out) {
      console.error('Usage: rom-patcher ROM PATCH OUT');
      process.exit(2);
    }
    try {
      const parsed = RomPatcher.parsePatchFile(new BinFile(patch));
      if (!parsed) throw new Error('Not a patch format I know');
      const patched = RomPatcher.applyPatch(new BinFile(rom), parsed, { requireValidation: true });
      const u8 = patched._u8array;
      require('fs').writeFileSync(out, Buffer.from(u8.buffer, u8.byteOffset, u8.byteLength));
    } catch (e) {
      console.error(patch + ': ' + e.message);
      process.exit(1);
    }
    EOF
    chmod +x $out/bin/rom-patcher
  '';

  meta = {
    description = "RomPatcher.js, with a CLI that fails when the patch does";
    homepage = "https://github.com/marcrobledo/RomPatcher.js";
    license = lib.licenses.mit;
    mainProgram = "rom-patcher";
  };
}
== packages/theme-palettes.nix
# packages/theme-palettes.nix -- build the palette bundles and foot fallbacks
#
# config/theme/themes/*.toml is the canonical source. The builder derives the
# shell roles from each theme and writes both the palette JSON bundles and
# the static foot files used for the pre-login fallback.
{
  runCommand,
  python3,
  ...
}: let
  themes = ../config/theme;
  builder = ../config/theme/scripts/palette.py;
in
  runCommand "theme-palettes" {
    nativeBuildInputs = [python3];
    PYTHONPATH = "${../config/theme/scripts}";
  } ''
    python3 ${builder} \
      --themes ${themes}/themes \
      --schemes ${themes}/schemes.json \
      --out $out
  ''


**Tool: shell**

**Input:**
```json
{
  "command": "grep -rn \"nvim\\|neovim\" modules config/nvim/lua --include='*.nix' --include='*.lua' -l | head -50; echo ---; grep -rn \"nvim\" modules --include='*.nix' | head -80"
}
```

modules/dev/clojure.nix
modules/dev/haskell.nix
modules/dev/java.nix
modules/editors/vim.nix
modules/shell/scripts.nix
config/nvim/lua/minimal/core/autocmds.lua
config/nvim/lua/minimal/core/diagnostic.lua
config/nvim/lua/minimal/core/lsp.lua
config/nvim/lua/minimal/core/opts.lua
config/nvim/lua/minimal/core/pack.lua
config/nvim/lua/minimal/core/treesitter.lua
config/nvim/lua/minimal/core/keymaps.lua
config/nvim/lua/minimal/pack/res/luasnip/snippets/c.lua
config/nvim/lua/minimal/pack/res/luasnip/snippets/fish.lua
config/nvim/lua/minimal/pack/res/luasnip/snippets/go.lua
config/nvim/lua/minimal/pack/res/luasnip/snippets/lua.lua
config/nvim/lua/minimal/pack/res/luasnip/snippets/markdown.lua
config/nvim/lua/minimal/pack/res/luasnip/snippets/python.lua
config/nvim/lua/minimal/pack/res/luasnip/snippets/sh.lua
config/nvim/lua/minimal/pack/res/luasnip/snippets/tex.lua
config/nvim/lua/minimal/pack/res/nvim-dap/dap/python.lua
config/nvim/lua/minimal/pack/res/vim-projectionist/projections/cpp.lua
config/nvim/lua/minimal/pack/specs/opt/blink-cmp.lua
config/nvim/lua/minimal/pack/specs/opt/cellular-automaton.lua
config/nvim/lua/minimal/pack/specs/opt/fzf-lua.lua
config/nvim/lua/minimal/pack/specs/opt/gitsigns.lua
config/nvim/lua/minimal/pack/specs/opt/img-clip.lua
config/nvim/lua/minimal/pack/specs/opt/luasnip.lua
config/nvim/lua/minimal/pack/specs/opt/markdown-preview.lua
config/nvim/lua/minimal/pack/specs/opt/molten-nvim.lua
config/nvim/lua/minimal/pack/specs/opt/nvim-colorizer.lua
config/nvim/lua/minimal/pack/specs/opt/nvim-dap-ui.lua
config/nvim/lua/minimal/pack/specs/opt/nvim-dap.lua
config/nvim/lua/minimal/pack/specs/opt/nvim-metals.lua
config/nvim/lua/minimal/pack/specs/opt/nvim-surround.lua
config/nvim/lua/minimal/pack/specs/opt/nvim-treesitter-endwise.lua
config/nvim/lua/minimal/pack/specs/opt/nvim-treesitter-incremental-selection.lua
config/nvim/lua/minimal/pack/specs/opt/nvim-treesitter-textobjects.lua
config/nvim/lua/minimal/pack/specs/opt/nvim-treesitter.lua
config/nvim/lua/minimal/pack/specs/opt/nvim-web-devicons.lua
config/nvim/lua/minimal/pack/specs/opt/one-small-step-for-vimkind.lua
config/nvim/lua/minimal/pack/specs/opt/otter.lua
config/nvim/lua/minimal/pack/specs/opt/quicker.lua
config/nvim/lua/minimal/pack/specs/opt/treesj.lua
config/nvim/lua/minimal/pack/specs/opt/ts-autotag.lua
config/nvim/lua/minimal/pack/specs/opt/ultimate-autopair.lua
config/nvim/lua/minimal/pack/specs/opt/vim-fugitive.lua
config/nvim/lua/minimal/pack/specs/opt/vim-table-mode.lua
config/nvim/lua/minimal/pack/specs/opt/vim-test.lua
config/nvim/lua/minimal/pack/specs/opt/vimtex.lua
---
modules/dev/clojure.nix:6:# support in config/nvim/after/lsp/clojure_lsp.lua.
modules/dev/haskell.nix:36:        # what config/nvim/after/lsp/hls.lua expects to find on PATH.
modules/dev/java.nix:60:      # config/nvim/after/lsp/jdtls.lua loads the debug adapter from this path.
modules/editors/vim.nix:14:  # Nightly (0.13+) for config/nvim's vim.pack + latest APIs. Taken as a
modules/editors/vim.nix:18:  # init, and a set VIMINIT makes nvim skip ~/.config/nvim/init.lua entirely
modules/editors/vim.nix:25:      Enable nerd-font icons in nvim. Sets $NVIM_NF, which
modules/editors/vim.nix:26:      config/nvim/lua/minimal/core/opts.lua reads at startup (any value
modules/editors/vim.nix:35:      vim # fallback when nvim is unusable; config/vim/vimrc is Bekaboo/dot's .vimrc
modules/editors/vim.nix:43:      ## For nvim-treesitter (grammars compile on demand via :TSInstall)
modules/editors/vim.nix:51:      ## Image previews (image.nvim's SIXEL backend; ghostscript renders PDFs)
modules/editors/vim.nix:61:      python3Packages.pynvim
modules/editors/vim.nix:63:      ## Config lint (config/nvim/Makefile)
modules/editors/vim.nix:68:      ## config/nvim/after/lsp; the rest resolve from PATH when installed)
modules/editors/vim.nix:75:      # nixd formats Nix with this (config/nvim/after/lsp/nixd.lua); alejandra
modules/editors/vim.nix:90:      # qmlls/qmllint/qmlformat for QML (config/nvim/after/lsp/qmlls.lua).
modules/editors/vim.nix:94:    # Symlink the whole config/nvim tree out of $XDG_CONFIG_HOME/nvim so edits
modules/editors/vim.nix:98:    home.configLink."nvim" = "${config.magi.configDir}/nvim";
modules/editors/vim.nix:105:    # store. Interactive shells still alias vim -> nvim below.
modules/editors/vim.nix:108:    # The ink colorscheme is rendered from the active palette into nvim's site
modules/editors/vim.nix:109:    # dir; it is never written into the checkout. config/nvim/colors/default.lua
modules/editors/vim.nix:110:    # stays as the plain fallback for a bare nvim.
modules/editors/vim.nix:111:    modules.wm.theme.files.nvim = {
modules/editors/vim.nix:113:      output_path = "${config.home.dataDir}/nvim/site/colors/ink.lua";
modules/editors/vim.nix:117:      vim = "nvim";
modules/editors/vim.nix:118:      v = "nvim";
modules/editors/vim.nix:121:    # config/nvim/lua/minimal/core/opts.lua gates its nerd-font icon set on
modules/editors/vim.nix:124:    # qmlls (config/nvim/after/lsp/qmlls.lua) runs with `-E`, i.e. it reads
modules/shell/scripts.nix:28:    "fo" # fuzzy-open a file from nvim's v:oldfiles
modules/shell/scripts.nix:45:    "nvim-restore" # reopen the workspace session autosaved for the cwd
modules/shell/scripts.nix:46:    "nvim-socks" # list/expose nvim server sockets
modules/shell/scripts.nix:71:    # tools (nvim, pandoc, gcc, imagemagick, ffmpeg, ghostscript, yt-dlp, tmux,


---

## Assistant

_Thinking:_

Need to examine modules/editors/vim.nix, core/pack.lua, utils/pack.lua, core/opts.lua, how plugins are installed via vim.pack and nvim-pack-lock.json, how config dir is located (stdpath config), and how it interacts with system store vs live. The wrapper should make `nix run` / `nix shell` provide neovim with config. Also need plugin availability? Currently vim.pack installs on first launch into data dir, prompting. For a nix package maybe we should preinstall plugins? Let's read relevant files.

**Tool: shell**

**Input:**
```json
{
  "command": "cat modules/editors/vim.nix; echo ===; cat config/nvim/lua/minimal/core/pack.lua; echo ===; ls config/nvim/lua/minimal/utils; cat config/nvim/lua/minimal/utils/pack.lua 2>/dev/null"
}
```

## modules/editor/vim.nix
#
# (neo)vim is my go-to editor. I am a vimmer at heart, after all.
{
  self,
  lib,
  config,
  pkgs,
  ...
}:
with lib;
with self.lib; let
  cfg = config.modules.editors.vim;
  # Nightly (0.13+) for config/nvim's vim.pack + latest APIs. Taken as a
  # package, not the input's overlay, which can mismatch the bundled
  # tree-sitter vendor hash. Taken unwrapped, not run through
  # wrapNeovimUnstable: the wrapper exports VIMINIT pointing at its generated
  # init, and a set VIMINIT makes nvim skip ~/.config/nvim/init.lua entirely
  # ($MYVIMRC stays empty, only plugin//after/ dirs still load).
  neovimNightly = self.inputs."neovim-nightly".packages.neovim;
in {
  options.modules.editors.vim = {
    enable = mkBoolOpt false;
    nerdFonts = mkOpt' types.bool false ''
      Enable nerd-font icons in nvim. Sets $NVIM_NF, which
      config/nvim/lua/minimal/core/opts.lua reads at startup (any value
      enables it; the terminal must also render a nerd font).
    '';
  };

  config = mkIf cfg.enable {
    user.packages = with pkgs; [
      editorconfig-core-c
      neovimNightly
      vim # fallback when nvim is unusable; config/vim/vimrc is Bekaboo/dot's .vimrc

      ## Finder / core (fzf-lua hard-errors without fzf; fd/rg fall back to find/grep)
      git
      fd
      ripgrep
      fzf

      ## For nvim-treesitter (grammars compile on demand via :TSInstall)
      gcc
      tree-sitter

      ## Clipboard provider (stock pkgs.neovim's wrapper supplies this; the
      ## unwrapped nightly needs it on PATH for unnamedplus to work)
      xclip

      ## Image previews (image.nvim's SIXEL backend; ghostscript renders PDFs)
      imagemagick
      ghostscript

      ## Plugin build toolchains (blink.cmp, LuaSnip, markdown-preview, molten)
      gnumake
      cargo
      rustc
      nodejs
      python3
      python3Packages.pynvim

      ## Config lint (config/nvim/Makefile)
      luaPackages.luacheck
      stylua

      ## Language servers, linters and formatters (curated subset of
      ## config/nvim/after/lsp; the rest resolve from PATH when installed)
      bash-language-server
      lua-language-server
      efm-langserver
      nil
      nixd
      alejandra
      # nixd formats Nix with this (config/nvim/after/lsp/nixd.lua); alejandra
      # is what `nix fmt` (treefmt) uses.
      nixfmt
      statix
      deadnix
      jq # deadnix JSON -> efm via jq (also used by terraform validate)
      marksman
      yaml-language-server
      ruff
      pyright
      gopls
      rust-analyzer
      clang-tools
      shellcheck
      shfmt
      # qmlls/qmllint/qmlformat for QML (config/nvim/after/lsp/qmlls.lua).
      qt6.qtdeclarative
    ];

    # Symlink the whole config/nvim tree out of $XDG_CONFIG_HOME/nvim so edits
    # take effect without a rebuild. Nyx uses native vim.pack with
    # stdpath('config')/lua/... spec discovery, so a single-file init.lua shim
    # would break spec collection -- the full tree must be on stdpath.
    home.configLink."nvim" = "${config.magi.configDir}/nvim";

    # ShellCheck reads $XDG_CONFIG_HOME/shellcheckrc (or ~/.shellcheckrc); the
    # shellcheck LSP above and plain CLI use share it.
    home.configLink."shellcheckrc" = "${config.magi.configDir}/shellcheckrc";

    # Plain vim's fallback config (Bekaboo/dot's .vimrc), snapshotted into the
    # store. Interactive shells still alias vim -> nvim below.
    home.file.".vimrc".source = "${self.configDir}/vim/vimrc";

    # The ink colorscheme is rendered from the active palette into nvim's site
    # dir; it is never written into the checkout. config/nvim/colors/default.lua
    # stays as the plain fallback for a bare nvim.
    modules.wm.theme.files.nvim = {
      input_path = "${config.magi.configDir}/theme/ink.template.lua";
      output_path = "${config.home.dataDir}/nvim/site/colors/ink.lua";
    };

    environment.shellAliases = {
      vim = "nvim";
      v = "nvim";
    };

    # config/nvim/lua/minimal/core/opts.lua gates its nerd-font icon set on
    # this being present; any value counts, so "1" is just conventional.
    #
    # qmlls (config/nvim/after/lsp/qmlls.lua) runs with `-E`, i.e. it reads
    # this variable for QML module dirs. The store binary does not infer its
    # own QML prefix, so qtdeclarative is explicit.
    environment.sessionVariables = mkMerge [
      (mkIf cfg.nerdFonts {
        NVIM_NF = "1";
      })
      {
        QML_IMPORT_PATH = concatMapStringsSep ":" (p: "${p}/lib/qt-6/qml") [
          pkgs.qt6.qtdeclarative
        ];
      }
    ];
  };
}
===
local utils = require('minimal.utils')

local config_path = vim.fn.stdpath('config') --[[@as string]]
local specs_start_path =
  vim.fs.joinpath(config_path, 'lua/minimal/pack/specs/start')
local specs_opt_path =
  vim.fs.joinpath(config_path, 'lua/minimal/pack/specs/opt')

---@param path string
---@return minimal.pack.spec[]
local function collect_specs(path)
  local specs = {} ---@type minimal.pack.spec[]
  local namespace = 'minimal.pack.specs.' .. vim.fs.basename(path)
  for spec in vim.fs.dir(path) do
    local name = vim.fn.fnamemodify(spec, ':r')
    table.insert(specs, require(string.format('%s.%s', namespace, name)))
  end
  return specs
end

---@param spec minimal.pack.spec
---@return boolean
local function is_builtin(spec)
  return utils.pack.is_builtin(spec)
end

---@param specs minimal.pack.spec[]
---@param builtin boolean
---@return minimal.pack.spec[]
local function filter_specs(specs, builtin)
  return vim.tbl_filter(function(spec)
    return is_builtin(spec) == builtin
  end, specs)
end

local specs_start = collect_specs(specs_start_path)
local specs_opt ---@type minimal.pack.spec[]?

---@return minimal.pack.spec[]
local function get_specs_opt()
  if not specs_opt then
    specs_opt = collect_specs(specs_opt_path)
  end
  return specs_opt
end

-- Built-in specs under `start` are loaded during init, while those under
-- `opt` are deferred until after the UI is ready.
utils.pack.add(filter_specs(specs_start, true))
utils.load.on_events(
  'UIEnter',
  'minimal.pack.load_builtin_opt',
  utils.load.schedule_wrap(function()
    utils.pack.add(filter_specs(get_specs_opt(), true))
  end)
)

if vim.env.NVIM_NO3RD then
  return
end

local specs_start_external = filter_specs(specs_start, false)

-- Load and manage all plugin specs on startup if a file is provided to nvim
-- or plugin dir does not exist (fresh install)
if vim.fn.argc(-1) > 0 or not vim.uv.fs_stat(utils.pack.root()) then
  utils.pack.add(
    vim.list_extend(specs_start_external, filter_specs(get_specs_opt(), false))
  )
  return
end

-- Defer loading plugin specs in `opt` if no files are given
-- Specs under `start` are always loaded on startup
utils.pack.add(specs_start_external)
utils.load.on_events(
  'UIEnter',
  'minimal.pack.load_external_opt',
  utils.load.schedule_wrap(function()
    utils.pack.add(filter_specs(get_specs_opt(), false))
  end)
)
utils.load.on_events(
  { 'CmdUndefined', 'SessionLoadPost', 'FileType' },
  'minimal.pack.load_external_opt',
  function()
    utils.pack.add(filter_specs(get_specs_opt(), false))
  end
)
===
buf.lua
cmd.lua
ctx.lua
dap.lua
fs.lua
git.lua
hl.lua
init.lua
json.lua
key.lua
load.lua
lsp.lua
lua.lua
opt.lua
opts.lua
pack.lua
snip
static
stl.lua
str.lua
syn.lua
tab.lua
term.lua
test.lua
ts.lua
web.lua
win.lua
local M = {}

---@class minimal.pack.structured_spec.data
---Mark plugin as optional
---
---Plugins marked as optional will not be installed, managed or enabled unless
---there's another spec for the same plugin with `optional=nil` or
---`optional=false`
---
---Useful for optional dependencies and plugins that are only used under
---specific conditions
---@field optional? boolean
---Whether the plugin should be enabled
---@field enabled? boolean
---@field deps? minimal.pack.spec|minimal.pack.spec[] Dependencies of the plugin, always loaded **before** the main plugin
---@field exts? minimal.pack.spec|minimal.pack.spec[] Extensions of the plugin, always loaded **after** the main plugin
---Build command for the plugin, useful for plugins that need
---compilation/building steps, can be a string, a list of string, or a function
---
---If it is a string with ':' prefix, `build` is treated as a vim command,
---otherwise it is treated as a sh command and executed with `sh -c`
---
---If it is a list of string, it is treated as a command following by its
---arguments
---
---If a function is provided, the function is called with the plugin spec and
---path to build the plugin
---@field build? string|string[]|fun(spec: minimal.pack.spec, path: string)
---@field init? fun(spec: minimal.pack.spec, path: string) Function to call at startup to setup the plugin
---Custom loader for the plugin
---
---When specified, `preload` and `postload` will not execute unless explicitly
---called in `loader`. The loader is fully responsible for loading the plugin
---and handling pre/post-load callbacks
---@field load? fun(spec: minimal.pack.spec, path: string, ...)
---@field preload? fun(spec: minimal.pack.spec, path: string, ...) Function to execute before loading the plugin
---@field postload? fun(spec: minimal.pack.spec, path: string, ...) Function to execute after loading the plugin
---Mark the plugin as lazy-loaded
---
---Unlike non-lazy plugins that are loaded on startup, lazy-loaded plugins can
---be loaded on specific keys, events, commands, or manually using
---`minimal.utils.pack.load()`
---@field lazy? boolean
---Whether the plugin is registered as a dependency/extension of another plugin
---Plugins that are both explicitly registered as stand-alone and as deps/exts
---have `asdeps=false`
---@field asdeps? boolean
---@field keys? minimal.load.key.spec|minimal.load.key.spec[] Keys that lazy-load the plugin
---@field events? minimal.load.event.spec|minimal.load.event.spec[] Events that lazy-load the plugin
---@field cmds? minimal.load.cmd.spec|minimal.load.cmd.spec[] Commands that lazy-load the plugin

---Extended pack spec with lazy-loading
---@class minimal.pack.structured_spec : vim.pack.Spec
---@field data? minimal.pack.structured_spec.data

---@alias minimal.pack.spec string|minimal.pack.structured_spec|vim.pack.Spec

---Merged plugin specs indexed by plugin source
---@type table<string, minimal.pack.structured_spec>
local specs_registry = {}

---Loaded plugins
---@type table<string, boolean>
local loaded = {}

---Plugins whose `init()` is already called
---@type table<string, boolean>
local initialized = {}

local module_src_prefix = 'module://'

---Check whether a plugin is a built-in Lua module
---@param spec minimal.pack.spec
---@return boolean
function M.is_builtin(spec)
  local src = type(spec) == 'string' and spec or spec.src
  return vim.startswith(src, module_src_prefix)
end

---Get the Lua module path for a built-in plugin
---@param spec minimal.pack.spec
---@return string
local function builtin_module(spec)
  local src = type(spec) == 'string' and spec or spec.src
  return src:sub(#module_src_prefix + 1)
end

---Get the registry key for a plugin spec
---@param spec minimal.pack.spec
---@return string
local function spec_key(spec)
  if type(spec) == 'string' then
    return spec
  end
  return spec.src
end

---Get plugin installation root dir
---@return string
function M.root()
  return vim.fs.joinpath(vim.fn.stdpath('data'), 'site/pack/core/opt')
end

---Get install path of a plugin given spec
---@param spec minimal.pack.spec
---@return string
function M.path(spec)
  if type(spec) == 'string' then
    return vim.fs.joinpath(M.root(), vim.fs.basename(spec))
  end
  if M.is_builtin(spec) then
    return vim.fn.stdpath('config') --[[@as string]]
  end
  return vim.fs.joinpath(M.root(), vim.fs.basename(spec.name or spec.src))
end

---Load a plugin with init, pre/post hooks, dependencies etc.
---@param spec minimal.pack.spec
---@param path string
---@param ... any Trigger arguments
function M.load(spec, path, ...)
  if type(spec) == 'string' then
    spec = { src = spec }
  end

  if spec.data and (spec.data.optional or spec.data.enabled == false) then
    return
  end

  local key = spec_key(spec)
  if loaded[key] then
    return
  end
  loaded[key] = true

  spec.data = spec.data or {}

  -- Dependencies must be loaded before current plugin
  if spec.data.deps then
    if not vim.islist(spec.data.deps) then
      spec.data.deps = { spec.data.deps }
    end
    for _, dep in
      ipairs(spec.data.deps --[=[@as minimal.pack.spec[]]=])
    do
      local dep_spec = specs_registry[spec_key(dep)]
      M.load(dep_spec, M.path(dep_spec))
    end
  end

  if M.is_builtin(spec) then
    require(builtin_module(spec))
  end

  -- Custom per-spec load function takes full control of loading that plugin,
  -- including running pre/post-loading hooks as only the custom loader
  -- knows when the plugin can be considered as 'loaded'
  if spec.data.load then
    spec.data.load(spec, path, ...)
  else
    if spec.data.preload then
      spec.data.preload(spec, path, ...)
    end

    if not M.is_builtin(spec) then
      pcall(vim.cmd.packadd, vim.fs.basename(path))
    end

    if spec.data.postload then
      spec.data.postload(spec, path, ...)
    end
  end

  -- Extensions should be loaded after current plugin
  if spec.data.exts then
    if not vim.islist(spec.data.exts) then
      spec.data.exts = { spec.data.exts }
    end
    for _, ext in
      ipairs(spec.data.exts --[=[@as minimal.pack.spec[]]=])
    do
      local ext_spec = specs_registry[spec_key(ext)]
      M.load(ext_spec, M.path(ext_spec))
    end
  end
end

---Lazy-load plugin for given plugin spec
---@param spec minimal.pack.spec
---@param path string
function M.lazy_load(spec, path)
  spec.data = spec.data or {}
  if spec.data.enabled == false then
    return
  end
  local key = spec_key(spec)

  if spec.data.init and not initialized[key] then
    spec.data.init(spec, path)
    initialized[key] = true
  end

  ---Whether the plugin is lazy-loaded
  ---Some plugin may set `spec.data.lazy` to `true` without setting
  ---cmd/key/event triggers to serve as a 'library'
  local lazy = spec.data.lazy

  for _, trig in ipairs({ 'cmds', 'keys', 'events' }) do
    if not spec.data[trig] then
      goto continue
    end
    lazy = true
    require('minimal.utils.load')['on_' .. trig](
      spec.data[trig],
      key,
      function(...)
        M.load(spec, path, ...)
      end
    )
    ::continue::
  end

  if not lazy and not (spec.data and spec.data.asdeps) then
    M.load(spec, path)
  end
end

---@class (partial) minimal.pack.structured_spec.opts : minimal.pack.structured_spec

---Add specified plugin spec with lazy-loading
---@param specs minimal.pack.spec|minimal.pack.spec[]
---@param default minimal.pack.structured_spec.opts? Default options to merge with the plugin spec table if the plugin is not registered
function M.register(specs, default)
  if not vim.islist(specs) then
    specs = { specs } ---@cast specs minimal.pack.spec[]
  end

  ---@cast specs minimal.pack.structured_spec[]
  for i, spec in ipairs(specs) do
    if type(spec) == 'string' then
      specs[i] = { src = spec }
    end
  end

  -- Set default fields in the spec, prepare for merging and registration
  for _, spec in ipairs(specs) do
    local key = spec_key(spec)
    local existing_spec = specs_registry[key]

    -- A plugin can flagged as an optional dependency of other plugins
    -- Optional plugins will not be installed and configured unless there's
    -- another spec for the same plugin without `data.optional` or with
    -- `data.optional` being `false`
    local optional = spec.data
      and spec.data.optional
      and (
        not existing_spec
        or existing_spec.data and existing_spec.data.optional
      )

    if not optional then
      spec.data = spec.data or {}
      spec.data.optional = false
    end
  end

  -- Actual registration
  for _, spec in ipairs(specs) do
    -- First register dependencies/Extensions
    if spec.data then
      if spec.data.deps then
        M.register(spec.data.deps, {
          data = { asdeps = true },
        })
      end
      if spec.data.exts then
        M.register(spec.data.exts, {
          data = { asdeps = true },
        })
      end
    end

    -- Then register self
    local key = spec_key(spec)
    local existing_spec = specs_registry[key]

    -- Dependency-only specs inherit `asdeps` from `default`; combine repeated
    -- registrations with AND so any standalone registration takes precedence
    local asdeps = spec.data and spec.data.asdeps
    if asdeps == nil and default and default.data then
      asdeps = default.data.asdeps
    end
    asdeps = asdeps == true
    if existing_spec then
      asdeps = asdeps
        and existing_spec.data ~= nil
        and existing_spec.data.asdeps == true
    end

    specs_registry[key] =
      vim.tbl_deep_extend('force', existing_spec or default or {}, spec)

    -- `asdeps` in the existing and new spec should be `AND`ed together
    if specs_registry[key].data then
      specs_registry[key].data.asdeps = asdeps
    end
  end
end

---Maps from plugin spec src to building status
---@type table<string, boolean>
local built = {}

---Build plugin, e.g. build c/rust lib, install node dependencies, etc.
---comment
---@param spec minimal.pack.spec
---@param path string
function M.build(spec, path)
  -- Prevent building a plugin for multiple times during dependency resolution
  if not spec.data or not spec.data.build or built[spec.src] then
    return
  end
  built[spec.src] = true

  -- Check whether the plugin is already built, if yes, don't re-build the
  -- plugin
  local built_file = vim.fs.joinpath(
    vim.fn.stdpath('state'),
    string.format('built_%s', spec.name or spec.src)
  )
  local built_info = require('minimal.utils.json').read(built_file)
  local stat = vim.uv.fs_stat(path)
  if stat and stat.ino == built_info.ino then
    return
  end

  vim.notify(string.format('[minimal.utils.pack] Building %s', spec.src))

  -- Build can be a function, a vim command (starting with ':'), or a shell
  -- command
  local success ---@type boolean
  local err ---@type string

  if vim.is_callable(spec.data.build) then
    success, err = pcall(spec.data.build --[[@as function]], spec, path)
  elseif
    vim.startswith(spec.data.build --[[@as string]], ':')
  then
    success, err = pcall(
      vim.cmd --[[@as function]],
      spec
        .data
        .build --[[@as string]]
        :gsub('^:', '')
    )
  else
    local o = vim
      .system(
        type(spec.data.build) == 'table' and spec.data.build
          or { 'sh', '-c', spec.data.build },
        { cwd = path }
      )
      :wait()
    success = o.code == 0
    err = o.stderr
  end

  if success then
    -- Mark the plugin as successfully built
    require('minimal.utils.json').write(
      built_file,
      vim.tbl_deep_extend('force', built_info, { ino = stat and stat.ino })
    )
    vim.notify(
      string.format(
        '[minimal.utils.pack] Successfully built plugin %s',
        spec.src
      )
    )
  else
    vim.notify(
      string.format(
        '[minimal.utils.pack] Error building plugin %s: %s',
        spec.src,
        err
      ),
      vim.log.levels.ERROR
    )
  end
end

local pack_add = vim.pack.add

---Built-in plugins whose lazy-loading handlers are already registered
---@type table<string, boolean>
local builtin_added = {}

---Wrapper of `vim.pack.add()` that handles lazy-loading, dependencies, etc.
---via the `data` field
---@param specs minimal.pack.spec|minimal.pack.spec[]
function M.add(specs)
  M.register(specs)

  -- Set autocmd to build plugin on pack changed (installed/updated)
  vim.api.nvim_create_autocmd('PackChanged', {
    group = vim.api.nvim_create_augroup(
      'minimal.pack.build',
      { clear = false }
    ),
    callback = function(args)
      if args.data.kind == 'delete' then
        return
      end
      M.build(args.data.spec, args.data.path)
    end,
  })

  specs = {}
  for _, spec in pairs(specs_registry) do
    if not spec.data or spec.data.enabled ~= false then
      if M.is_builtin(spec) then
        local key = spec_key(spec)
        if not builtin_added[key] then
          builtin_added[key] = true
          M.lazy_load(spec, M.path(spec))
        end
      elseif not spec.data or not spec.data.optional then
        table.insert(specs, spec)
      end
    end
  end

  -- `vim.pack.add()` throws error if previous confirm is denied
  -- This happens if installation of plugins under `start` is denied
  -- first, then plugin specs under `opt` is collected and managed
  if not vim.tbl_isempty(specs) then
    pcall(pack_add, specs, {
      load = function(args)
        M.build(args.spec, args.path)
        M.lazy_load(args.spec, args.path)
      end,
    })
  end
end

return M


**Tool: shell**

**Input:**
```json
{
  "command": "cat config/nvim/lua/minimal/core/opts.lua; echo ===; grep -rn \"stdpath\\|XDG_CONFIG\\|NVIM_APPNAME\\|config_dir\\|DOT_DIR\\|HOME\" config/nvim/lua config/nvim/init.lua config/nvim/after config/nvim/autoload | head -100"
}
```

local load = require('minimal.utils.load')

vim.g.has_ui = #vim.api.nvim_list_uis() > 0
vim.g.has_nf = vim.env.TERM ~= 'linux' and vim.env.NVIM_NF ~= nil

vim.opt.exrc = true
vim.opt.confirm = true
vim.opt.timeout = false
vim.opt.colorcolumn = '80'
vim.opt.cursorlineopt = 'number'
vim.opt.cursorline = true
vim.opt.helpheight = 10
vim.opt.showmode = false
vim.opt.mousemoveevent = true
vim.opt.number = true
vim.opt.ruler = true
vim.opt.pumheight = 16
vim.opt.scrolloff = 2
vim.opt.sidescrolloff = 8
vim.opt.signcolumn = 'yes:1'
vim.opt.splitright = true
vim.opt.splitbelow = true
vim.opt.swapfile = false
vim.opt.undofile = true
vim.opt.wrap = false
vim.opt.linebreak = true
vim.opt.breakindent = true
vim.opt.smoothscroll = true
vim.opt.ignorecase = true
vim.opt.smartcase = true
vim.opt.completeopt = 'menuone'
vim.opt.tabclose = 'uselast'

-- Find recursively under current directory
vim.opt.path:append('**')

-- Defer shada reading
do
  vim.opt.shada = ''

  ---Restore 'shada' option and read from shada once
  local function rshada()
    vim.opt.shada = vim.api.nvim_get_option_info2('shada', {}).default
    pcall(vim.cmd.rshada)
  end

  load.on_events('BufReadPre', 'minimal.opt.shada', rshada)
  load.on_events('UIEnter', 'minimal.opt.shada', load.schedule_wrap(rshada))
end

-- Folding
vim.opt.foldlevelstart = 99
vim.opt.foldtext = ''
vim.opt.foldmethod = 'indent'
vim.opt.foldopen:remove('block') -- make `{`/`}` skip over folds

-- Recognize numbered lists when formatting text and
-- continue comments on new lines
--
-- Don't auto-wrap non-comment text by default
vim.opt.formatoptions:append('normc')
vim.opt.formatoptions:remove('t')

-- Treat number as signed/unsigned based on preceding whitespaces when
-- incrementing/decrementing numbers
vim.opt.nrformats:append('blank')

-- Spell check
do
  vim.opt.spellsuggest = 'best,9'
  vim.opt.spellcapcheck = ''
  vim.opt.spelllang = 'en,cjk'
  vim.opt.spelloptions = 'camel'

  load.on_events(
    'UIEnter',
    'minimal.opt.spell',
    load.schedule_wrap(function()
      ---Buffers where spellcheck is enabled
      ---@type table<integer, true>
      local bufs = {}

      for _, win in ipairs(vim.api.nvim_list_wins()) do
        if
          require('minimal.utils.opt').spell:was_locally_set({ win = win })
        then
          goto continue
        end
        vim.api.nvim_win_call(win, function()
          vim.opt.spell = true
        end)
        bufs[vim.fn.winbufnr(win)] = true
        ::continue::
      end

      -- Restart treesitter to correctly apply `@spell` nodes
      for buf, _ in pairs(bufs) do
        if require('minimal.utils.ts').is_active(buf) then
          pcall(vim.treesitter.start, buf)
        end
      end
    end)
  )
end

-- Cursor shape
vim.opt.gcr = {
  'i-c-ci-ve:blinkoff500-blinkon500-block-TermCursor',
  'n-v:block-Curosr/lCursor',
  'o:hor50-Curosr/lCursor',
  'r-cr:hor20-Curosr/lCursor',
}

-- Use histogram algorithm for diffing, generates more readable diffs in
-- situations where two lines are swapped
vim.opt.diffopt:append({
  'algorithm:histogram',
  'indent-heuristic',
  'linematch:60',
})

-- Use system clipboard
vim.api.nvim_create_autocmd('UIEnter', {
  once = true,
  callback = vim.schedule_wrap(function()
    vim.opt.clipboard:append('unnamedplus')
  end),
})

-- Align columns in quickfix window
vim.opt.quickfixtextfunc = [[v:lua.require'minimal.utils.opts'.qftf]]

---@param args table
---@return string[]
function _G._qftf(args)
  local qflist = args.quickfix == 1
      and vim.fn.getqflist({ id = args.id, items = 0 }).items
    or vim.fn.getloclist(args.winid, { id = args.id, items = 0 }).items

  if vim.tbl_isempty(qflist) then
    return {}
  end

  local fname_str_cache = {}
  local lnum_str_cache = {}
  local col_str_cache = {}
  local type_str_cache = {}
  local nr_str_cache = {}

  local fname_width_cache = {}
  local lnum_width_cache = {}
  local col_width_cache = {}
  local type_width_cache = {}
  local nr_width_cache = {}

  ---Traverse the qflist and get the maximum display width of the
  ---transformed string; cache the transformed string and its width
  ---in table `str_cache` and `width_cache` respectively
  ---@param trans fun(item: table): string|number
  ---@param max_width_allowed integer?
  ---@param str_cache table
  ---@param width_cache table
  ---@return integer
  local function _traverse(trans, max_width_allowed, str_cache, width_cache)
    max_width_allowed = max_width_allowed or math.huge
    local max_width_seen = 0
    for i, item in ipairs(qflist) do
      local str = tostring(trans(item))
      local width = vim.fn.strdisplaywidth(str)
      str_cache[i] = str
      width_cache[i] = width
      if width > max_width_seen then
        max_width_seen = width
      end
    end
    return math.min(max_width_allowed, max_width_seen)
  end

  ---@param item table
  ---@return string
  local function _fname_trans(item)
    local bufnr = item.bufnr
    local module = item.module
    local filename = item.filename
    return module and module ~= '' and module
      or filename and filename ~= '' and filename
      or vim.fn.fnamemodify(vim.api.nvim_buf_get_name(bufnr), ':~:.')
  end

  ---@param item table
  ---@return string|integer
  local function _lnum_trans(item)
    if item.lnum == item.end_lnum or item.end_lnum == 0 then
      return item.lnum
    end
    return string.format('%s-%s', item.lnum, item.end_lnum)
  end

  ---@param item table
  ---@return string|integer
  local function _col_trans(item)
    if item.col == item.end_col or item.end_col == 0 then
      return item.col
    end
    return string.format('%s-%s', item.col, item.end_col)
  end

  local type_sign_map = {
    E = 'ERROR',
    W = 'WARN',
    I = 'INFO',
    N = 'HINT',
  }

  ---@param item table
  ---@return string
  local function _type_trans(item)
    -- Sometimes `item.type` will contain unprintable characters,
    -- e.g. items in the qflist of `:helpg vim`
    local type = (type_sign_map[item.type] or item.type):gsub('[^%g]', '')
    return type == '' and '' or ' ' .. type
  end

  ---@param item table
  ---@return string
  local function _nr_trans(item)
    return item.nr <= 0 and '' or ' ' .. item.nr
  end

  -- stylua: ignore start
  local max_width = math.ceil(vim.go.columns / 2)
  local fname_width = _traverse(_fname_trans, max_width, fname_str_cache, fname_width_cache)
  local lnum_width = _traverse(_lnum_trans, max_width, lnum_str_cache, lnum_width_cache)
  local col_width = _traverse(_col_trans, max_width, col_str_cache, col_width_cache)
  local type_width = _traverse(_type_trans, max_width, type_str_cache, type_width_cache)
  local nr_width = _traverse(_nr_trans, max_width, nr_str_cache, nr_width_cache)
  -- stylua: ignore end

  local lines = {} ---@type string[]
  local format_str = vim.go.termguicolors and '%s %s:%s%s%s %s'
    or '%s│%s:%s%s%s│ %s'

  local function _fill_item(idx, item)
    local fname = fname_str_cache[idx]
    local fname_cur_width = fname_width_cache[idx]

    if item.lnum == 0 and item.col == 0 and item.text == '' then
      table.insert(lines, fname)
      return
    end

    local lnum = lnum_str_cache[idx]
    local col = col_str_cache[idx]
    local type = type_str_cache[idx]
    local nr = nr_str_cache[idx]

    local lnum_cur_width = lnum_width_cache[idx]
    local col_cur_width = col_width_cache[idx]
    local type_cur_width = type_width_cache[idx]
    local nr_cur_width = nr_width_cache[idx]

    table.insert(
      lines,
      string.format(
        format_str,
        -- Do not use `string.format()` here because it only allows
        -- at most 99 characters for alignment and alignment is
        -- based on byte length instead of display length
        fname .. string.rep(' ', fname_width - fname_cur_width),
        string.rep(' ', lnum_width - lnum_cur_width) .. lnum,
        col .. string.rep(' ', col_width - col_cur_width),
        type .. string.rep(' ', type_width - type_cur_width),
        nr .. string.rep(' ', nr_width - nr_cur_width),
        item.text
      )
    )
  end

  for i, item in ipairs(qflist) do
    _fill_item(i, item)
  end

  return lines
end

vim.opt.backup = true
vim.opt.backupdir:remove('.')

vim.opt.list = true
vim.opt.listchars = {
  tab = '  ',
  trail = '·',
}
vim.opt.fillchars = {
  fold = '·',
  foldsep = ' ',
  eob = ' ',
}

if vim.g.has_nf then
  vim.opt.fillchars:append({
    foldopen = '',
    foldclose = '',
  })
else
  vim.opt.fillchars:append({
    foldopen = 'v',
    foldclose = '>',
  })
end

vim.api.nvim_create_autocmd('UIEnter', {
  once = true,
  callback = function()
    if vim.opt.termguicolors:get() then
      vim.opt.listchars:append({ nbsp = '␣' })
      vim.opt.fillchars:append({ diff = '╱' })
    end
  end,
})

-- Netrw settings
vim.g.netrw_banner = 0
vim.g.netrw_cursor = 5
vim.g.netrw_keepdir = 0
vim.g.netrw_keepj = ''
vim.g.netrw_list_hide = [[\(^\|\s\s\)\zs\.\S\+]]
vim.g.netrw_liststyle = 1
vim.g.netrw_localcopydircmd = 'cp -r'

-- Fzf settings
vim.g.fzf_layout = {
  window = {
    width = 0.8,
    height = 0.8,
    pos = 'center',
  },
}
vim.env.FZF_DEFAULT_OPTS = (vim.env.FZF_DEFAULT_OPTS or '')
  .. ' --border=sharp --margin=0 --padding=0'

-- Disable plugins shipped with nvim
vim.g.loaded_2html_plugin = 0
vim.g.loaded_matchit = 0
vim.g.loaded_spellfile_plugin = 0
vim.g.loaded_tutor_mode_plugin = 0

-- Lazy-load some runtime files
vim.g.loaded_remote_plugins = 0
vim.g.loaded_python3_provider = 0

---Load runtime files, including remote plugin and (Python3) providers
---@return nil
local function load_runtime()
  vim.g.loaded_remote_plugins = nil
  vim.g.loaded_python3_provider = nil
  vim.cmd.runtime('plugin/rplugin.vim')
  vim.cmd.runtime('provider/python3.vim')
end

load.on_events(
  { 'FileType', 'BufReadPre', 'BufWritePost' },
  'minimal.load_runtime',
  load_runtime
)

load.on_cmds('UpdateRemotePlugins', 'minimal.load_runtime', load_runtime)
===
config/nvim/lua/minimal/core/autocmds.lua:605:    vim.fs.joinpath(vim.fn.stdpath('state'), 'colors.json')
config/nvim/lua/minimal/core/pack.lua:3:local config_path = vim.fn.stdpath('config') --[[@as string]]
config/nvim/lua/minimal/pack/res/nvim-dap/dap/bash.lua:14:      vim.fn.stdpath('data') --[[@as string]],
config/nvim/lua/minimal/pack/res/nvim-dap/dap/bash.lua:27:      vim.fn.stdpath('data') --[[@as string]],
config/nvim/lua/minimal/pack/res/nvim-dap/dap/bash.lua:31:      vim.fn.stdpath('data') --[[@as string]],
config/nvim/lua/minimal/pack/specs/opt/gitsigns.lua:37:            gitdir = vim.env.DOT_DIR,
config/nvim/lua/minimal/pack/specs/opt/vim-fugitive.lua:556:          and vim.b[buf].git_dir ~= vim.env.DOT_DIR
config/nvim/lua/minimal/pack/specs/opt/vim-fugitive.lua:576:          vim.fn.FugitiveDetect(vim.env.DOT_DIR)
config/nvim/lua/minimal/pack/specs/opt/vim-fugitive.lua:613:          vim.b.git_dir = vim.env.DOT_DIR
config/nvim/lua/minimal/pack/specs/opt/vim-fugitive.lua:614:          vim.env.GIT_DIR = vim.env.DOT_DIR
config/nvim/lua/minimal/pack/specs/opt/vim-fugitive.lua:644:              { git_dir = vim.env.DOT_DIR }
config/nvim/lua/minimal/plugin/im/backends/init.lua:20:  vim.fs.joinpath(vim.fn.stdpath('config'), 'lua/minimal/plugin/im/backends')
config/nvim/lua/minimal/plugin/jupytext.lua:5:  return vim.fs.joinpath(vim.fn.stdpath('cache') --[[@as string]], 'jupytext')
config/nvim/lua/minimal/plugin/session.lua:43:  dir = vim.fs.joinpath(vim.fn.stdpath('data') --[[@as string]], 'session'),
config/nvim/lua/minimal/utils/pack.lua:101:  return vim.fs.joinpath(vim.fn.stdpath('data'), 'site/pack/core/opt')
config/nvim/lua/minimal/utils/pack.lua:112:    return vim.fn.stdpath('config') --[[@as string]]
config/nvim/lua/minimal/utils/pack.lua:328:    vim.fn.stdpath('state'),
config/nvim/after/lsp/lua-language-server.lua:15:  (vim.env.DOTFILES_HOME or '/etc/magi') .. '/config/hypr/lib',
config/nvim/after/lsp/nixd.lua:20:---exported by `nix develop` (DOTFILES_HOME) and Magi login (see
config/nvim/after/lsp/nixd.lua:31:  local env = vim.env.DOTFILES_HOME or vim.env.DOTFILES


**Tool: shell**

**Input:**
```json
{
  "command": "cat config/nvim/lua/minimal/pack/specs/start/*.lua; echo ===; head -80 config/nvim/lua/minimal/pack/specs/opt/nvim-treesitter.lua; echo ===; head -80 config/nvim/lua/minimal/pack/specs/opt/blink-cmp.lua; echo ===; cat config/nvim/lua/minimal/pack/specs/opt/markdown-preview.lua"
}
```

---@type minimal.pack.spec
return {
  src = 'module://minimal.plugin.colorcolumn',
  data = {
    enabled = not vim.g.vscode,
    postload = function()
      require('minimal.plugin.colorcolumn').setup()
    end,
  },
}
---@type minimal.pack.spec
-- SIXEL works in foot (and through tmux); snacks.image would need the Kitty
-- graphics protocol, which foot does not speak. Oil's preview reuses this
-- setup, so the plugin is loaded at startup and only configured when the
-- terminal can actually render images. Markdown/typst popups also need their
-- treesitter parsers (`:TSInstall markdown markdown_inline`).
return {
  src = 'https://github.com/3rd/image.nvim',
  data = {
    postload = function()
      local term = vim.env.TERM or ''
      local sixel = term:match('^foot') ~= nil
        or (
          vim.env.TMUX ~= nil
          and (term:match('^tmux') or term:match('^screen'))
        )
      if not sixel then
        return
      end
      if
        vim.fn.executable('magick') == 0
        and vim.fn.executable('convert') == 0
      then
        return
      end

      require('image').setup({
        backend = 'sixel',
        processor = 'magick_cli',
        integrations = {
          markdown = {
            enabled = true,
            only_render_image_at_cursor = true,
            only_render_image_at_cursor_mode = 'popup',
          },
          asciidoc = {
            enabled = true,
            only_render_image_at_cursor = true,
            only_render_image_at_cursor_mode = 'popup',
          },
          rst = { enabled = true },
          typst = {
            enabled = true,
            only_render_image_at_cursor = true,
            only_render_image_at_cursor_mode = 'popup',
          },
        },
      })
    end,
  },
}
---@type minimal.pack.spec
return {
  src = 'module://minimal.plugin.intro',
  data = {
    enabled = not vim.g.vscode,
  },
}
---@type minimal.pack.spec
return {
  src = 'module://minimal.plugin.jupytext',
  data = {
    enabled = not vim.g.vscode,
    events = { event = 'BufReadCmd', pattern = '*.ipynb' },
    postload = function()
      require('minimal.plugin.jupytext').setup()
    end,
  },
}
---@type minimal.pack.spec
return {
  src = 'module://minimal.plugin.multicursor',
  data = {
    enabled = not vim.g.vscode,
    postload = function()
      require('minimal.plugin.multicursor').setup()
    end,
  },
}
---@type minimal.pack.spec
return {
  src = 'https://github.com/stevearc/oil.nvim',
  data = {
    deps = {
      {
        src = 'https://github.com/kyazdani42/nvim-web-devicons',
        data = { optional = true },
      },
      {
        -- Ensure that img-clip is loaded before oil to prevent its `vim.paste`
        -- handler from overriding oil's
        src = 'https://github.com/HakonHarnes/img-clip.nvim',
        data = { optional = true },
      },
    },
    cmds = 'Oil',
    keys = {
      mode = { 'n', 'x' },
      lhs = '-',
      opts = { desc = "Edit current file's directory" },
    },
    ---Load oil on startup only when editing a directory
    init = function(spec, path)
      vim.g.loaded_fzf_file_explorer = 0
      vim.g.loaded_nvim_dir_plugin = 0
      vim.g.loaded_netrw = 0
      vim.g.loaded_netrwPlugin = 0

      vim.api.nvim_create_autocmd('BufEnter', {
        nested = true,
        -- Use `vim.schedule()` here to wait session to be loaded and
        -- buffer attributes, e.g. buffer name, to be updated before
        -- checking if the buffer is a directory buffer
        callback = vim.schedule_wrap(function(args)
          ---Checks if the given buffer is an uninitialized directory buffer
          ---@param buf integer
          ---@return boolean
          local function is_uninitialized_dir_buf(buf)
            if not vim.api.nvim_buf_is_valid(buf) or vim.bo[buf].bt ~= '' then
              return false
            end

            local bufname = vim.api.nvim_buf_get_name(buf)
            if bufname == '' then
              return false
            end

            -- Only load oil.nvim if the buffer is a non-existing file
            -- (e.g. scp:// or oil:// paths) or is an existing directory
            if
              not bufname:match('://')
              and (vim.uv.fs_stat(bufname) or {}).type ~= 'directory'
            then
              return false
            end

            return true
          end

          if not is_uninitialized_dir_buf(args.buf) then
            return
          end

          -- If the autocmd is already deleted, it means that another event has
          -- triggered this callback and loaded oil.nvim, thus we should early
          -- return and avoid re-loading it
          if not pcall(vim.api.nvim_del_autocmd, args.id) then
            return
          end

          require('minimal.utils.pack').load(spec, path)

          -- Try initialize all visible directory buffers cuz we can have
          -- multiple unloaded dir buffers when after loading a session file
          for _, buf in ipairs(vim.api.nvim_list_bufs()) do
            if is_uninitialized_dir_buf(buf) then
              vim.api.nvim_buf_call(buf, function()
                -- Use `bang=true` to avoid prompts asking for whether to save
                -- changes for temp buffers e.g. otter.nvim's buffers when
                -- `vim.opt.confirm` is set
                vim.cmd.edit({ bang = true })
              end)
            end
          end
        end),
      })
    end,
    preload = function()
      local to_lpeg = vim.glob.to_lpeg

      ---HACK: override `vim.glob.to_lpeg()` to avoid 'invalid glob' error, see
      ---https://github.com/stevearc/oil.nvim/issues/672
      ---@param pattern string
      ---@return vim.lpeg.Pattern|string
      ---@diagnostic disable-next-line: duplicate-set-field
      function vim.glob.to_lpeg(pattern)
        local ok, lpeg_pattern = pcall(to_lpeg, pattern)
        if not ok then
          return pattern
        end
        return lpeg_pattern
      end
    end,
    postload = function()
      local oil = require('oil')
      local oil_config = require('oil.config')
      local oil_view = require('oil.view')
      local icons = require('minimal.utils.static').icons
      local icon_file = vim.trim(icons.File)
      local icon_dir = vim.trim(icons.Folder)

      local preview_wins = {} ---@type table<integer, integer>
      local preview_bufs = {} ---@type table<integer, integer>
      ---@type table<integer, { path: string, width: integer, height: integer, image: table }>
      local preview_images = {}
      local preview_debounce = 0 -- ms
      local preview_decorate_debounce = 16 -- ms
      local preview_request_last_timestamp = 0
      local preview_decorate_last_timestamp = 0

      ---Change window-local directory to `dir`
      ---@param dir string
      ---@return nil
      local function lcd(dir)
        local ok = pcall(vim.cmd.lcd, {
          vim.fn.fnameescape(dir),
          mods = {
            silent = true,
            emsg_silent = true,
          },
        })
        if not ok then
          vim.notify('[oil.nvim] failed to cd to ' .. dir, vim.log.levels.WARN)
        end
      end

      ---Remove the image.nvim preview rendered in `win`
      ---@param win integer
      local function preview_image_clear(win)
        local entry = preview_images[win]
        if not entry then
          return
        end
        preview_images[win] = nil

        local image = entry.image
        pcall(function()
          -- Keep image.nvim from reviving this image on the next WinResized.
          image.window = nil
          image.buffer = nil
          image:clear()
        end)
      end

      ---End preview for oil window `win`
      ---Close preview window and delete preview buffer
      ---@param oil_win? integer oil window ID
      ---@return nil
      local function preview_finish(oil_win)
        oil_win = oil_win or vim.api.nvim_get_current_win()
        local preview_win = preview_wins[oil_win]
        local preview_buf = preview_bufs[oil_win]
        if preview_win then
          preview_image_clear(preview_win)
        end
        if
          preview_win
          and vim.api.nvim_win_is_valid(preview_win)
          and vim.fn.winbufnr(preview_win) == preview_buf
        then
          vim.api.nvim_win_close(preview_win, true)
        end
        if preview_buf and vim.api.nvim_win_is_valid(preview_buf) then
          vim.api.nvim_win_close(preview_buf, true)
        end
        preview_wins[oil_win] = nil
        preview_bufs[oil_win] = nil
      end

      ---@return string
      local function preview_get_filler()
        return vim.opt_local.fillchars:get().diff or '-'
      end

      ---Generate lines to show a message when preview is not available
      ---@param msg string
      ---@param height integer
      ---@param width integer
      ---@return string[]
      local function preview_msg(msg, height, width)
        local lines = {}
        local fillchar = preview_get_filler()
        local msglen = #msg + 4
        local padlen_l = math.max(0, math.floor((width - msglen) / 2))
        local padlen_r = math.max(0, width - msglen - padlen_l)
        local line_fill = fillchar:rep(width)
        local half_fill_l = fillchar:rep(padlen_l)
        local half_fill_r = fillchar:rep(padlen_r)
        local line_above = half_fill_l
          .. string.rep(' ', msglen)
          .. half_fill_r
        local line_below = line_above
        local line_msg = half_fill_l .. '  ' .. msg .. '  ' .. half_fill_r
        local half_height_u = math.max(0, math.floor((height - 3) / 2))
        local half_height_d = math.max(0, height - 3 - half_height_u)
        for _ = 1, half_height_u do
          table.insert(lines, line_fill)
        end
        table.insert(lines, line_above)
        table.insert(lines, line_msg)
        table.insert(lines, line_below)
        for _ = 1, half_height_d do
          table.insert(lines, line_fill)
        end
        return lines
      end

      ---@param buf integer
      ---@return string?
      local function preview_buf_get_path(buf)
        if not vim.api.nvim_buf_is_valid(buf) then
          return
        end
        return vim.fn.bufname(buf):match('oil_preview_%d+://(.*)')
      end

      ---Disable window options, e.g. spell, number, signcolumn, etc. in given window
      ---@param win integer? default to current window
      local function preview_disable_win_opts(win)
        vim.api.nvim_win_call(win or 0, function()
          vim.opt_local.spell = false
          vim.opt_local.number = false
          vim.opt_local.relativenumber = false
          vim.opt_local.signcolumn = 'no'
          vim.opt_local.foldcolumn = '0'
          vim.opt_local.statuscolumn = ''
          vim.opt_local.winbar = ''
        end)
      end

      ---Set window options, e.g. spell, number, signcolumn, etc. to global value
      ---@param win integer? default to current window
      local function preview_restore_win_opts(win)
        vim.api.nvim_win_call(win or 0, function()
          vim.opt_local.spell = vim.go.spell
          vim.opt_local.number = vim.go.number
          vim.opt_local.relativenumber = vim.go.relativenumber
          vim.opt_local.signcolumn = vim.go.signcolumn
          vim.opt_local.foldcolumn = vim.go.foldcolumn
          vim.opt_local.statuscolumn = vim.go.statuscolumn
          vim.opt_local.winbar = vim.go.winbar
        end)
      end

      local image_extensions = {
        'png',
        'jpg',
        'jpeg',
        'gif',
        'webp',
        'avif',
        'bmp',
        'tif',
        'tiff',
        'svg',
      }

      ---@param path string
      ---@return boolean
      local function preview_is_image(path)
        local ext = vim.fn.fnamemodify(path, ':e'):lower()
        return vim.tbl_contains(image_extensions, ext)
      end

      ---Render `path` as an image in preview window `win`
      ---@param win integer
      ---@param path string
      ---@return boolean
      local function preview_image(win, path)
        local ok, image_api = pcall(require, 'image')
        if not ok then
          return false
        end

        local buf = vim.api.nvim_win_get_buf(win)
        local width = vim.api.nvim_win_get_width(win)
        local height = vim.api.nvim_win_get_height(win)
        local entry = preview_images[win]
        if
          entry
          and entry.path == path
          and entry.width == width
          and entry.height == height
        then
          return true
        end

        preview_image_clear(win)

        local loaded, image = pcall(image_api.from_file, path, {
          window = win,
          buffer = buf,
          x = 0,
          y = 0,
          width = width,
          height = height,
          max_width_window_percentage = 100,
          max_height_window_percentage = 100,
        })
        if not loaded or not image then
          return false
        end

        -- Replace the previous text/binary preview with an empty canvas.
        vim.treesitter.stop(buf)
        vim.bo[buf].syntax = ''
        vim.b[buf]._oil_preview_updated = nil
        vim.b[buf]._oil_preview_msg_shown = nil
        vim.b[buf]._oil_preview_syntax_bufname = nil

        vim.bo[buf].modifiable = true
        vim.api.nvim_buf_set_lines(buf, 0, -1, false, {})
        vim.bo[buf].modified = false
        vim.bo[buf].modifiable = false

        preview_disable_win_opts(win)
        vim.wo[win].cursorline = false
        vim.wo[win].wrap = false
        vim.wo[win].spell = false

        local rendered = pcall(image.render, image)
        if not rendered then
          pcall(image.clear, image)
          return false
        end

        preview_images[win] = {
          path = path,
          width = width,
          height = height,
          image = image,
        }
        return true
      end

      ---Colorize preview buffer with syntax highlighting, set win opts, etc.
      ---@param win integer?
      ---@param hl boolean? whether to set syntax highlighting in preivew buffer, default `true`
      local function preview_decorate(win, hl)
        win = win or 0
        hl = hl ~= false

        if not vim.api.nvim_win_is_valid(win) then
          return
        end

        local buf = vim.fn.winbufnr(win)
        local bufname = vim.fn.bufname(buf)
        local path = preview_buf_get_path(buf)
        if not path then
          return
        end

        -- Add syntax highlighting for message fillers
        if vim.b[buf]._oil_preview_msg_shown == bufname then
          -- Set some window options if showing messages instead of preview
          preview_disable_win_opts(win)
          if hl then
            vim.api.nvim_buf_call(buf, function()
              vim.treesitter.stop(buf)
              vim.bo.syntax = ''
              vim.cmd.syntax(
                string.format(
                  'match NonText /\\V%s/',
                  vim.fn.escape(preview_get_filler(), '/?')
                )
              )
            end)
          end
          return
        end

        -- Add syntax highlighting to directories or files
        vim.uv.fs_stat(
          path,
          vim.schedule_wrap(function(_, stat)
            if not stat or preview_buf_get_path(buf) ~= path then
              return
            end

            -- Add syntax highlighting for `ls` output
            if stat.type == 'directory' then
              -- Disable window decorations when previewing a directory to match oil
              -- window appearance
              preview_disable_win_opts(win)
              if hl then
                vim.api.nvim_buf_call(buf, function()
                  vim.treesitter.stop(buf)
                  vim.bo.syntax = ''
                  vim.cmd([[
                    syn match OilDirPreviewHeader /^total.*/
                    syn match OilDirPreviewTypeFile /^-/ nextgroup=OilDirPreviewFilePerms skipwhite
                    syn match OilDirPreviewTypeDir /^d/ nextgroup=OilDirPreviewDirPerms skipwhite
                    syn match OilDirPreviewTypeFifo /^p/ nextgroup=OilDirPreviewFifoPerms skipwhite
                    syn match OilDirPreviewTypeLink /^l/ nextgroup=OilDirPreviewLinkPerms skipwhite
                    syn match OilDirPreviewTypeSocket /^s/ nextgroup=OilDirPreviewSocketPerms skipwhite

                    for type in ['File', 'Dir', 'Fifo', 'Link', 'Socket']
                      exe substitute('syn match OilDirPreview%sPerms /\v[-rwxs]{9}[\.\@\+]?/ contained
                                    \ contains=OilDirPreviewPermRead,OilDirPreviewPermWrite,
                                             \ OilDirPreviewPermExec,OilDirPreviewPermSetuid,
                                             \ OilDirPreviewPermNone,OilDirPreviewSecurityContext,
                                             \ OilDirPreviewSecurityExtended
                                    \ nextgroup=OilDirPreview%sNumHardLinksNormal,
                                              \ OilDirPreview%sNumHardLinksMulti
                                    \ skipwhite', '%s', type, 'g')
                      exe substitute('syn match OilDirPreview%sNumHardLinksNormal /1/ contained nextgroup=OilDirPreview%sUser skipwhite', '%s', type, 'g')
                      exe substitute('syn match OilDirPreview%sNumHardLinksMulti /\v[2-9]\d*|1\d+/ contained nextgroup=OilDirPreview%sUser skipwhite', '%s', type, 'g')
                      exe substitute('syn match OilDirPreview%sUser /\v\S+/ contained nextgroup=OilDirPreview%sGroup skipwhite', '%s', type, 'g')
                      exe substitute('syn match OilDirPreview%sGroup /\v\S+/ contained nextgroup=OilDirPreview%sSize skipwhite', '%s', type, 'g')
                      exe substitute('syn match OilDirPreview%sSize /\v\S+/ contained nextgroup=OilDirPreview%sTime skipwhite', '%s', type, 'g')
                      exe substitute('syn match OilDirPreview%sTime /\v(\S+\s+){3}/ contained
                                    \ nextgroup=OilDirPreview%s,OilDirPreview%sHidden
                                    \ skipwhite', '%s', type, 'g')

                      exe substitute('hi def link OilDirPreview%sNumHardLinksNormal Number', '%s', type, 'g')
                      exe substitute('hi def link OilDirPreview%sNumHardLinksMulti OilDirPreview%sNumHardLinksNormal', '%s', type, 'g')
                      exe substitute('hi def link OilDirPreview%sSize Number', '%s', type, 'g')
                      exe substitute('hi def link OilDirPreview%sTime String', '%s', type, 'g')
                      exe substitute('hi def link OilDirPreview%sUser Operator', '%s', type, 'g')
                      exe substitute('hi def link OilDirPreview%sGroup Structure', '%s', type, 'g')
                   endfor

                    syn match OilDirPreviewPermRead /r/ contained
                    syn match OilDirPreviewPermWrite /w/ contained
                    syn match OilDirPreviewPermExec /x/ contained
                    syn match OilDirPreviewPermSetuid /s/ contained
                    syn match OilDirPreviewPermNone /-/ contained
                    syn match OilDirPreviewSecurityContext /\./ contained
                    syn match OilDirPreviewSecurityExtended /@\|+/ contained

                    syn match OilDirPreviewDir /[^.].*/ contained
                    syn match OilDirPreviewFile /[^.].*/ contained
                    syn match OilDirPreviewSocket /[^.].*/ contained
                    syn match OilDirPreviewLink /[^.].*/ contained contains=OilDirPreviewLinkTarget
                    syn match OilDirPreviewLinkTarget /->.*/ contained

                    syn match OilDirPreviewDirHidden /\..*/ contained
                    syn match OilDirPreviewFileHidden /\..*/ contained
                    syn match OilDirPreviewSocketHidden /\..*/ contained
                    syn match OilDirPreviewLinkHidden /\..*/ contained contains=OilDirPreviewLinkTargetHidden
                    syn match OilDirPreviewLinkTargetHidden /->.*/ contained

                    hi def link OilDirPreviewHeader Title
                    hi def link OilDirPreviewTypeFile OilTypeFile
                    hi def link OilDirPreviewTypeDir OilTypeDir
                    hi def link OilDirPreviewTypeFifo OilTypeFifo
                    hi def link OilDirPreviewTypeLink OilTypeLink
                    hi def link OilDirPreviewTypeSocket OilTypeSocket

                    hi def link OilDirPreviewPermRead OilPermissionRead
                    hi def link OilDirPreviewPermWrite OilPermissionWrite
                    hi def link OilDirPreviewPermExec OilPermissionExecute
                    hi def link OilDirPreviewPermSetuid OilPermissionSetuid
                    hi def link OilDirPreviewPermNone OilPermissionNone
                    hi def link OilDirPreviewSecurityContext OilSecurityContext
                    hi def link OilDirPreviewSecurityExtended OilSecurityExtended

                    hi def link OilDirPreviewDir OilDir
                    hi def link OilDirPreviewFile OilFile
                    hi def link OilDirPreviewLink OilLink
                    hi def link OilDirPreviewLinkTarget OilLinkTarget
                    hi def link OilDirPreviewSocket OilSocket

                    hi def link OilDirPreviewDirHidden OilDirHidden
                    hi def link OilDirPreviewFileHidden OilFileHidden
                    hi def link OilDirPreviewLinkHidden OilLinkHidden
                    hi def link OilDirPreviewLinkTargetHidden OilLinkTargetHidden
                    hi def link OilDirPreviewSocketHidden OilSocketHidden
                  ]])
                end)
              end
              return
            end

            -- Add syntax/treesitter highlighting for normal files
            if vim.b[buf]._oil_preview_syntax_bufname == bufname then
              preview_restore_win_opts(win)
              if not hl then
                return
              end

              local ft = vim.api.nvim_buf_call(buf, function()
                return vim.filetype.match({
                  buf = buf,
                  filename = path,
                })
              end)
              if not ft then
                vim.treesitter.stop(buf)
                vim.bo[buf].syntax = ''
                return
              end

              if not pcall(vim.treesitter.start, buf, ft) then
                vim.treesitter.stop(buf)
                vim.bo[buf].syntax = ft
              end
            end
          end)
        )
      end

      ---@param win integer
      ---@param lines string[]
      ---@param path string
      local function preview_win_set_lines(win, lines, path)
        if not vim.api.nvim_win_is_valid(win) then
          return
        end

        local buf = vim.fn.winbufnr(win)
        if preview_buf_get_path(buf) ~= path then
          return
        end

        -- Disable syntax when scrolling through files to improve speed
        vim.treesitter.stop(buf)
        vim.bo[buf].syntax = ''

        vim.bo[buf].modifiable = true
        vim.api.nvim_buf_set_lines(buf, 0, -1, false, {})
        vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
        vim.bo[buf].modifiable = false

        preview_decorate(win, false)

        preview_decorate_last_timestamp = preview_decorate_last_timestamp + 1
        local current_decorate_timestamp = preview_decorate_last_timestamp
        vim.defer_fn(function()
          if preview_decorate_last_timestamp == current_decorate_timestamp then
            preview_decorate(win)
          end
        end, preview_decorate_debounce)
      end

      ---@param win integer
      ---@param all boolean? load all lines from file, default false
      local function preview_set_lines(win, all)
        local buf = vim.api.nvim_win_get_buf(win)
        local bufname = vim.fn.bufname(buf)

        local path = preview_buf_get_path(buf)
        if not path then
          return
        end

        if preview_is_image(path) and preview_image(win, path) then
          vim.b[buf]._oil_preview_updated = bufname
          return
        end
        preview_image_clear(win)

        if vim.b[buf]._oil_preview_updated == bufname then
          return
        end

        vim.b[buf]._oil_preview_updated = nil
        if all then
          vim.b[buf]._oil_preview_updated = bufname
        end

        local stat = vim.uv.fs_stat(path)
        local win_height = vim.api.nvim_win_get_height(win)
        local win_width = vim.api.nvim_win_get_width(win)
        local num_lines = all and vim.g.bigfile_max_lines
          or math.min(win_height, vim.g.bigfile_max_lines or math.huge)

        if not stat then
          vim.b[buf]._oil_preview_msg_shown = bufname
          preview_win_set_lines(
            win,
            preview_msg('Invalid path', win_height, win_width),
            path
          )
          return
        end

        -- Preview directories
        if stat.type == 'directory' then
          if vim.fn.executable('ls') == 0 then
            preview_win_set_lines(
              win,
              preview_msg(
                '`ls` is required to previous directories',
                win_height,
                win_width
              ),
              path
            )
            return
          end

          vim.system(
            {
              'ls',
              oil_config.view_options.show_hidden and '-lhA' or '-lh',
              path,
            },
            { text = true },
            vim.schedule_wrap(function(obj)

[lines 702-979 of 1762 cut (9 KB); full output saved to /home/gerson/.local/share/opencode/shell/f2c439b4651efd528dd57666692e9ee18a1fda6a/sh_2b48745b1001DHvHsgSsuVET1R.out]

        ['s'] = 'OilPermissionSetuid',
      }, {
        __index = function()
          return 'OilDir'
        end,
      })

      local type_hlgroups = setmetatable({
        ['-'] = 'OilTypeFile',
        ['d'] = 'OilTypeDir',
        ['p'] = 'OilTypeFifo',
        ['l'] = 'OilTypeLink',
        ['s'] = 'OilTypeSocket',
      }, {
        __index = function()
          return 'OilTypeFile'
        end,
      })

      oil.setup({
        columns = {
          {
            'type',
            icons = {
              directory = 'd',
              fifo = 'p',
              file = '-',
              link = 'l',
              socket = 's',
            },
            highlight = function(type_str)
              return type_hlgroups[type_str]
            end,
          },
          {
            'permissions',
            highlight = function(permission_str)
              local hls = {}
              for i = 1, #permission_str do
                local char = permission_str:sub(i, i)
                table.insert(hls, { permission_hlgroups[char], i - 1, i })
              end
              return hls
            end,
          },
          { 'size', highlight = 'Number' },
          { 'mtime', highlight = 'String' },
          {
            'icon',
            default_file = icon_file,
            directory = icon_dir,
            add_padding = false,
          },
        },
        buf_options = {
          textwidth = 0,
          buflisted = false,
          bufhidden = 'hide',
        },
        win_options = {
          spell = false,
          number = false,
          relativenumber = false,
          signcolumn = 'no',
          foldcolumn = '0',
          colorcolumn = '',
          winbar = '',
        },
        watch_for_changes = true,
        cleanup_delay_ms = false,
        delete_to_trash = true,
        skip_confirm_for_simple_edits = true,
        prompt_save_on_select_new_entry = true,
        use_default_keymaps = false,
        view_options = {
          is_always_hidden = function(name)
            return name == '..'
          end,
        },
        keymaps = {
          ['g?'] = 'actions.show_help',
          ['K'] = preview_mapping,
          ['<C-k>'] = preview_mapping,
          ['-'] = 'actions.parent',
          ['='] = 'actions.select',
          ['+'] = 'actions.select',
          ['<CR>'] = 'actions.select',
          ['<C-h>'] = 'actions.toggle_hidden',
          ['gh'] = 'actions.toggle_hidden',
          -- Conflict with `gs...` keymaps defined in
          -- `lua/pack/specs/opt/nvim-treesitter-textobjects.lua`
          -- and `lua/pack/specs/opt/treesj.lua`, use `nowait` to avoid lagging
          -- due to conflict
          ['gs'] = { 'actions.change_sort', mode = 'n', nowait = true },
          ['gx'] = 'actions.open_external',
          ['<LocalLeader>y'] = 'actions.copy_to_system_clipboard',
          ['<LocalLeader>p'] = 'actions.paste_from_system_clipboard',
          -- Drag and drop
          -- Source: https://github.com/ndavd/dotfiles/blob/7af6efa64007c9e28ca5461c101034c2d5d53000/.config/nvim/lua/plugins/oil.lua#L15
          ['<LocalLeader>d'] = {
            mode = { 'x', 'n' },
            buffer = true,
            desc = 'Drag and drop entry under the cursor',
            callback = function()
              local lnum_cur = vim.fn.line('.')
              local lnum_other = vim.fn.line('v')
              local entries = {}
              for lnum = math.min(lnum_cur, lnum_other), math.max(lnum_cur, lnum_other) do
                table.insert(entries, oil.get_entry_on_line(0, lnum))
              end
              local dir = oil.get_current_dir()
              if vim.tbl_isempty(entries) or not dir then
                return
              end

              local cmd ---@type string[]
              if vim.fn.has('linux') == 1 then
                cmd = { 'dragon-drop' }
              elseif vim.fn.has('mac') == 1 then
                cmd = {
                  'osascript',
                  '-e',
                  [[
                    on run argv
                      set file_items to {}
                      repeat with file_path in argv
                        set file_item to POSIX file (contents of file_path)
                        set end of file_items to file_item as alias
                      end repeat
                      tell application "Finder"
                        activate
                        reveal file_items
                      end tell
                    end run
                  ]],
                  '--',
                }
              end

              if not cmd then
                vim.notify(
                  '[oil.nvim] system not supported',
                  vim.log.levels.WARN
                )
                return
              end

              if vim.fn.executable(cmd[1]) == 0 then
                vim.notify(
                  string.format('[oil.nvim] `%s` is not executable', cmd[1]),
                  vim.log.levels.WARN
                )
                return
              end

              vim.system(vim.list_extend(
                cmd,
                vim
                  .iter(entries)
                  :map(function(entry)
                    return vim.fs.joinpath(dir, entry.name)
                  end)
                  :totable()
              ))
            end,
          },
          ['go'] = {
            mode = 'n',
            buffer = true,
            desc = 'Choose an external program to open the entry under the cursor',
            callback = function()
              local entry = oil.get_cursor_entry()
              local dir = oil.get_current_dir()
              if not entry or not dir then
                return
              end
              local entry_path = vim.fs.joinpath(dir, entry.name)
              local open_cmd ---@type string?
              vim.ui.input(
                { prompt = 'Open with: ', completion = 'shellcmd' },
                function(response)
                  open_cmd = response
                end
              )
              if not open_cmd then
                return
              end
              -- Use `sh -c` to allow user to supply command with flags, e.g.
              -- `open -a Firefox`
              vim.system(
                {
                  'sh',
                  '-c',
                  open_cmd .. ' ' .. vim.fn.fnameescape(entry_path),
                },
                vim.schedule_wrap(function(o)
                  -- Show command stdout for usages e.g. `sha256sum <file>`
                  if o.stdout then
                    vim.notify(o.stdout)
                  end
                  if o.code ~= 0 then
                    vim.notify(
                      string.format(
                        '[oil.nvim] failed to open file (exit code %d): %s',
                        o.code,
                        o.stderr
                      ),
                      vim.log.levels.ERROR
                    )
                  end
                end)
              )
            end,
          },
          ['gY'] = {
            mode = 'n',
            buffer = true,
            desc = 'Yank the full filepath of the entry under the cursor to a register',
            callback = function()
              local entry = oil.get_cursor_entry()
              local dir = oil.get_current_dir()
              if not entry or not dir then
                return
              end
              local entry_path =
                vim.fn.fnamemodify(vim.fs.joinpath(dir, entry.name), ':~')
              vim.fn.setreg('"', entry_path)
              vim.fn.setreg(vim.v.register, entry_path)
              vim.notify(
                string.format(
                  "[oil.nvim] yanked '%s' to register '%s'",
                  entry_path,
                  vim.v.register
                )
              )
            end,
          },
          ['gy'] = {
            mode = 'n',
            buffer = true,
            desc = 'Yank the relative filepath (to project root) of the entry under the cursor to a register',
            callback = function()
              local entry = oil.get_cursor_entry()
              local dir = oil.get_current_dir()
              if not entry or not dir then
                return
              end
              local entry_path = vim.fs.joinpath(dir, entry.name)
              local root_path = require('minimal.utils.fs').root(entry_path)
              entry_path = root_path and vim.fs.relpath(root_path, entry_path)
                or entry_path
              vim.fn.setreg('"', entry_path)
              vim.fn.setreg(vim.v.register, entry_path)
              vim.notify(
                string.format(
                  "[oil.nvim] yanked '%s' to register '%s'",
                  entry_path,
                  vim.v.register
                )
              )
            end,
          },
        },
        keymaps_help = {
          border = 'solid',
        },
        float = {
          border = 'solid',
          win_options = {
            winblend = 0,
          },
        },
        preview = {
          border = 'solid',
          win_options = {
            winblend = 0,
          },
        },
        progress = {
          border = 'solid',
          win_options = {
            winblend = 0,
          },
        },
      })

      -- Override `-` to use `:Oil` to open parent dir, previously mapped in
      -- `core.keymaps`
      vim.keymap.set(
        { 'n', 'x' },
        '-',
        vim.cmd.Oil,
        { desc = "Edit current file's directory" }
      )

      local groupid = vim.api.nvim_create_augroup('minimal.oil', {})
      vim.api.nvim_create_autocmd('BufEnter', {
        desc = 'Ensure that oil buffers are not listed.',
        group = groupid,
        pattern = 'oil://*',
        callback = function(args)
          vim.bo[args.buf].buflisted = false
        end,
      })

      ---Change cwd in oil buffer to follow the directory shown in the buffer
      ---@param buf integer? default to current buffer
      local function oil_cd(buf)
        buf = vim._resolve_bufnr(buf)
        if not vim.api.nvim_buf_is_valid(buf) or vim.bo[buf].ft ~= 'oil' then
          return
        end

        vim.api.nvim_buf_call(buf, function()
          local oildir = vim.fs.normalize(oil.get_current_dir() or '')
          if vim.fn.isdirectory(oildir) == 0 then
            return
          end

          for _, win in ipairs(vim.fn.win_findbuf(buf)) do
            vim.api.nvim_win_call(win, function()
              -- Always change local cwd without checking if current cwd is already
              -- `oildir`, else setting local cwd for preview window can change
              -- (global) cwd of oil buffer unexpectedly
              lcd(oildir)
            end)
          end
        end)
      end

      for _, buf in ipairs(vim.api.nvim_list_bufs()) do
        oil_cd(buf)
      end

      vim.api.nvim_create_autocmd({ 'BufEnter', 'TextChanged' }, {
        desc = 'Set cwd to follow directory shown in oil buffers.',
        group = groupid,
        pattern = 'oil://*',
        nested = true, -- fire `DirChanged` event
        callback = function(args)
          oil_cd(args.buf)
        end,
      })

      ---Record alternate file in dir buffers.
      ---@param buf? integer
      local function oil_record_alt_file(buf)
        buf = vim._resolve_bufnr(buf)
        if not vim.api.nvim_buf_is_valid(buf) or vim.bo[buf].ft ~= 'oil' then
          return
        end

        if vim.fn.isdirectory(vim.api.nvim_buf_get_name(buf)) == 1 then
          vim.b[buf]._alt_file = vim.fn.bufnr('#')
        end
      end

      ---Set last cursor position in oil buffers when editing parent dir
      ---@param buf? integer
      local function oil_set_cursor(buf)
        buf = vim._resolve_bufnr(buf)
        if not vim.api.nvim_buf_is_valid(buf) or vim.bo[buf].ft ~= 'oil' then
          return
        end

        -- Only set cursor position when first entering an oil buffer in current window
        -- This prevents cursor from resetting to the original file when switching
        -- between oil and preview windows, e.g.
        -- 1. Open `foo/bar.txt`
        -- 2. Run `:e %:p:h` to open `foo/` in oil - cursor starts on `bar.txt`
        -- 3. Open preview window
        -- 4. Move cursor to different files in oil buffer
        -- 5. Switch to preview window
        -- 6. Switch back to oil buffer
        -- Without this check, cursor would incorrectly reset to `bar.txt`
        -- Setting a boolean flag i.e. set `_oil_entered` to `true` or `false`
        -- is not enough because oil reuses buffers for the same directory, consider
        -- the following case:
        -- 1. `:vsplit`
        -- 2. `:e .` to open oil in one split
        -- 3. `:close`
        -- 4. `:e .` to open oil in another split (reuse oil buffer!)
        -- If we use a boolean flag for `_oil_entered`, we will not able to set cursor
        -- position in oil buffer on step 4 because the flag is set in step 2.
        local win = vim.api.nvim_get_current_win()
        if vim.b[buf]._oil_entered == win then
          return
        end
        vim.b[buf]._oil_entered = win

        -- Place cursor on the alternate buffer if we are opening
        -- the parent directory of the alternate buffer
        local alt_file = vim.fn.bufnr('#')
        if not vim.api.nvim_buf_is_valid(alt_file) then
          return
        end

        -- Because we use `:e <dir>` to open oil, the alternate file will be a dir
        -- buffer. Retrieve the "real" alternate buffer (file buffer) we recorded
        -- in the dir buffer
        local _alt_file = vim.b[alt_file]._alt_file
        if _alt_file and vim.api.nvim_buf_is_valid(_alt_file) then
          alt_file = _alt_file
        end
        local bufname_alt = vim.api.nvim_buf_get_name(alt_file)
        local parent_url, basename =
          oil.get_buffer_parent_url(bufname_alt, true)
        if basename then
          if
            not oil_config.view_options.show_hidden
            and oil_config.view_options.is_hidden_file(
              basename,
              (function()
                for _, b in ipairs(vim.api.nvim_list_bufs()) do
                  if vim.api.nvim_buf_get_name(b) == basename then
                    return b
                  end
                end
              end)()
            )
          then
            oil_view.toggle_hidden()
          end
          oil_view.set_last_cursor(parent_url, basename)
          oil_view.maybe_set_cursor()
        end
      end

      oil_record_alt_file(0)
      oil_set_cursor(0)

      vim.api.nvim_create_autocmd('BufEnter', {
        desc = 'Set last cursor position in oil buffers when editing parent dir.',
        group = groupid,
        pattern = 'oil://*',
        callback = function(args)
          oil_record_alt_file(args.buf)
          oil_set_cursor(args.buf)
        end,
      })

      require('minimal.utils.hl').persist(function()
        local hl = require('minimal.utils.hl')

        hl.set(0, 'OilDir', { fg = 'Directory' })
        hl.set(0, 'OilDirIcon', { fg = 'Directory' })
        hl.set(0, 'OilLink', { fg = 'Constant' })
        hl.set(0, 'OilLinkTarget', { fg = 'Special' })
        hl.set(0, 'OilCopy', { fg = 'DiagnosticSignHint', bold = true })
        hl.set(0, 'OilMove', { fg = 'DiagnosticSignWarn', bold = true })
        hl.set(0, 'OilChange', { fg = 'DiagnosticSignWarn', bold = true })
        hl.set(0, 'OilCreate', { fg = 'DiagnosticSignInfo', bold = true })
        hl.set(0, 'OilDelete', { fg = 'DiagnosticSignError', bold = true })
        hl.set(0, 'OilPermissionNone', { fg = 'NonText' })
        hl.set(0, 'OilPermissionRead', { fg = 'DiagnosticSignWarn' })
        hl.set(0, 'OilPermissionWrite', { fg = 'DiagnosticSignError' })
        hl.set(0, 'OilPermissionExecute', { fg = 'DiagnosticSignInfo' })
        hl.set(0, 'OilPermissionSetuid', { fg = 'DiagnosticSignHint' })
        hl.set(0, 'OilSecurityContext', { fg = 'Special' })
        hl.set(0, 'OilSecurityExtended', { fg = 'Special' })
        hl.set(0, 'OilTypeDir', { fg = 'Directory' })
        hl.set(0, 'OilTypeFifo', { fg = 'Special' })
        hl.set(0, 'OilTypeFile', { fg = 'NonText' })
        hl.set(0, 'OilTypeLink', { fg = 'Constant' })
        hl.set(0, 'OilTypeSocket', { fg = 'OilSocket' })
      end)

      ---Drag & drop files into oil buffer
      ---Source: https://github.com/HakonHarnes/img-clip.nvim/blob/main/plugin/img-clip.lua
      vim.paste = (function(cb)
        return function(lines, phase)
          if vim.bo.ft ~= 'oil' then
            cb(lines, phase)
            return
          end

          -- Don't handle streamed and multi-line paste
          if phase ~= -1 or #lines ~= 1 then
            cb(lines, phase)
            return
          end

          local uri = lines[1]
          local fname = vim.fs.basename(uri:gsub('/+$', ''))
          local buf = vim.api.nvim_get_current_buf()
          local current_dir = oil.get_current_dir()
          local dest = vim.fs.joinpath(current_dir, fname)

          ---Refresh oil buffer
          local function oil_refresh_place_cursor()
            if not vim.api.nvim_buf_is_valid(buf) then
              return
            end
            oil_view.render_buffer_async(buf, {}, function()
              if not vim.api.nvim_buf_is_valid(buf) then
                return
              end
              vim.api.nvim_buf_call(buf, function()
                oil_view.set_last_cursor(vim.api.nvim_buf_get_name(buf), fname)
                oil_view.maybe_set_cursor()
              end)
            end)
          end

          -- Paste file from web url
          if string.match(uri, '^https?://[^/]+/[^.]+') then
            require('minimal.utils.web').get(
              uri,
              dest,
              vim.schedule_wrap(function(o)
                if o.code == 0 then
                  oil_refresh_place_cursor()
                  return
                end
                vim.notify(
                  string.format(
                    "[oil.nvim] failed to fetch from '%s': %s",
                    uri,
                    o.stderr
                  ),
                  vim.log.levels.WARN
                )
              end)
            )
            return
          end

          -- Paste file from path
          local path = uri:gsub('^file://', '')
          vim.uv.fs_stat(path, function(_, stat)
            if not stat then
              vim.schedule(function()
                vim.notify(
                  string.format("[oil.nvim] invalid path: '%s'", path),
                  vim.log.levels.WARN
                )
              end)
              return
            end

            require('oil.fs').recursive_move(
              stat.type,
              path,
              dest,
              vim.schedule_wrap(function(err)
                if not err then
                  oil_refresh_place_cursor()
                  return
                end
                vim.notify(
                  string.format(
                    "[oil.nvim] failed to move from '%s' to '%s': %s",
                    path,
                    dest,
                    err
                  ),
                  vim.log.levels.WARN
                )
              end)
            )
          end)
        end
      end)(vim.paste)
    end,
  },
}
---@type minimal.pack.spec
return {
  src = 'module://minimal.plugin.statuscolumn',
  data = {
    enabled = not vim.g.vscode,
  },
}
---@type minimal.pack.spec
return {
  src = 'module://minimal.plugin.statusline',
  data = {
    enabled = not vim.g.vscode,
  },
}
---@type minimal.pack.spec
return {
  src = 'module://minimal.plugin.tabline',
  data = {
    enabled = not vim.g.vscode,
  },
}
---@type minimal.pack.spec
return {
  src = 'module://minimal.plugin.term',
  data = {
    enabled = not vim.g.vscode,
    events = 'TermOpen',
    postload = function()
      require('minimal.plugin.term').setup()
    end,
  },
}
---@type minimal.pack.spec
return {
  src = 'https://github.com/xiyaowong/transparent.nvim',
  data = {
    postload = function()
      require('transparent').setup({
        extra_groups = {
          'NormalSpecial',
        },
      })

      require('transparent').clear_prefix('Winbar')
    end,
  },
}
---@type minimal.pack.spec
return {
  src = 'module://minimal.plugin.vscode',
  data = {
    enabled = not not vim.g.vscode,
    postload = function()
      require('minimal.plugin.vscode').setup()
    end,
  },
}
---@type minimal.pack.spec
return {
  src = 'module://minimal.plugin.winbar',
  data = {
    enabled = not vim.g.vscode,
    events = 'FileType',
    keys = {
      { lhs = '<Leader>;', opts = { desc = 'Pick symbols in winbar' } },
      {
        lhs = '[;',
        opts = { desc = 'Go to start of current context' },
      },
      { lhs = '];', opts = { desc = 'Select next context' } },
    },
    postload = function()
      require('minimal.plugin.winbar').setup({
        bar = { hover = false },
      })

      local winbar_api = require('minimal.plugin.winbar.api')

      vim.keymap.set('n', '<Leader>;', winbar_api.pick, {
        desc = 'Pick symbols in winbar',
      })
      vim.keymap.set('n', '[;', winbar_api.goto_context_start, {
        desc = 'Go to start of current context',
      })
      vim.keymap.set('n', '];', winbar_api.select_next_context, {
        desc = 'Select next context',
      })
    end,
  },
}
===
---@type minimal.pack.spec
return {
  src = 'https://github.com/nvim-treesitter/nvim-treesitter',
  version = 'main', -- master branch is deprecated
  data = {
    build = function()
      vim.cmd.packadd('nvim-treesitter')
      require('nvim-treesitter.install').update()
    end,
    cmds = {
      'TSInstall',
      'TSInstallFromGrammar',
      'TSUninstall',
      'TSUpdate',
    },
    -- Skip loading nvim-treesitter for plugin-specific filetypes containing
    -- underscores (e.g. 'cmp_menu') to improve initial cmdline responsiveness
    -- on slower systems
    events = { event = 'FileType', pattern = '[^_]\\+' },
  },
}
===
---@type minimal.pack.spec
return {
  src = 'https://github.com/saghen/blink.cmp',
  version = vim.version.range('^1'),
  data = {
    optional = vim.g.vscode,
    deps = {
      {
        src = 'https://github.com/L3MON4D3/LuaSnip',
        data = { optional = true },
      },
      {
        src = 'https://github.com/kyazdani42/nvim-web-devicons',
        data = { optional = true },
      },
    },
    -- https://github.com/Saghen/blink.cmp/issues/145#issuecomment-2483686337
    -- https://github.com/Saghen/blink.cmp/issues/145#issuecomment-2492759016
    build = string.format(
      '%s cargo build --release',
      vim.env.TERMUX_VERSION
          and 'RUSTC_BOOTSTRAP=1 RUSTFLAGS="-C link-args=-lluajit"'
        or ''
    ),
    events = { 'InsertEnter', 'CmdlineEnter' },
    postload = function()
      local icons = require('minimal.utils.static.icons')
      local has_ls, ls = pcall(require, 'luasnip')
      local has_devicons, devicons = pcall(require, 'nvim-web-devicons')
      local blink_source_utils = require('blink.cmp.sources.cmdline.utils')
      local blink_ctx = require('blink.cmp.completion.trigger.context')

      ---@param ctx blink.cmp.DrawItemContext
      ---@return boolean
      local function is_file_compl(ctx)
        return ctx.source_id == 'path'
          -- Opencode has slash commands (starting with `/`) and file references,
          -- both provided by the 'opencode_mentions' source. Show file icons only
          -- for file require.
          or ctx.source_id == 'opencode_mentions' and not vim.startswith(
            ctx.label,
            '/'
          )
          or vim.tbl_contains(
            { 'dir', 'file', 'file_in_path', 'runtime' },
            blink_source_utils.get_completion_type(blink_ctx.get_mode())
          )
      end

      ---@param items blink.cmp.CompletionItem[]
      ---@return boolean
      local function is_expr_compl(items)
        return items[1] and items[1].source_id == 'cmdline'
          or vim.tbl_contains(
            { 'function', 'expression' },
            blink_source_utils.get_completion_type(blink_ctx.get_mode())
          )
      end

      ---@param path string
      ---@return boolean
      local function is_directory(path)
        return vim.endswith(path, '/') or vim.fn.isdirectory(path) == 1
      end

      require('blink.cmp').setup({
        enabled = function()
          return vim.fn.reg_recording() == '' and vim.fn.reg_executing() == ''
        end,
        fuzzy = {
          -- Don't error when rust fuzzy lib is unavailable
          implementation = pcall(require, 'blink.cmp.fuzzy.rust')
              and 'prefer_rust'
            or 'lua',
        },
        completion = {
          list = {
            selection = {
              preselect = false,
              auto_insert = true,
===
---@type minimal.pack.spec
return {
  src = 'https://github.com/iamcco/markdown-preview.nvim',
  data = {
    build = 'cd app && npm install && cd - && git restore .',
    cmds = {
      'MarkdownPreview',
      'MarkdownPreviewStop',
      'MarkdownPreviewToggle',
    },
    init = function()
      vim.g.mkdp_filetypes = { 'markdown' }
      vim.g.mkdp_auto_close = 0
      vim.g.mkdp_theme = 'light'
    end,
    postload = function()
      vim.api.nvim_exec_autocmds('FileType', {
        group = 'mkdp_init',
        buffer = 0,
      })
    end,
  },
}

**Tool: shell**

**Input:**
```json
{
  "command": "cat lib/modules.nix; echo ===; ls config/nvim/after config/nvim/after/lsp; echo ===; cat config/nvim/tests/minimal_init.lua 2>/dev/null | head -50; ls config/nvim/tests"
}
```

{lib}: let
  inherit (builtins) attrValues readDir pathExists;
  inherit
    (lib)
    attrNames
    concatMap
    concatMapAttrs
    filter
    hasPrefix
    hasSuffix
    id
    removeSuffix
    ;

  # The rule every walker shares for a plain file: only .nix files count, minus
  # default.nix (a directory's own entry point, taken as the directory) and
  # flake.nix (never a module).
  isModuleFile = n: v: v == "regular" && n != "default.nix" && n != "flake.nix" && hasSuffix ".nix" n;

  # Walks DIR one level deep and returns { <name> = ...; }, dropping the ".nix"
  # suffix from file names. Module files are mapped through FN; directories are
  # mapped through ONDIR. Skip files/dirs prefixed with '_'.
  walk = onDir: dir: fn: let
    dir' = toString dir;
  in
    concatMapAttrs
    (
      n: v: let
        path = "${dir'}/${n}";
      in
        if hasPrefix "_" n
        then {}
        else if v == "directory"
        then onDir n path fn
        else if isModuleFile n v
        then {${removeSuffix ".nix" n} = fn path;}
        else {}
    )
    (readDir dir');
in rec {
  # dir -> fn :: attrs
  #
  # Maps every module directly under DIR through FN. A directory counts as a
  # module only if it holds a default.nix, in which case FN gets the directory.
  mapModules = walk (
    n: path: fn:
      if pathExists "${path}/default.nix"
      then {${n} = fn path;}
      else {}
  );

  # dir -> fn :: listOf any
  #
  # mapModules, as a list of its values.
  mapModules' = dir: fn: attrValues (mapModules dir fn);

  # dir -> fn :: attrs (attrs (attrs ...))
  #
  # Creates a file tree where each leaf is the result of FN. Like mapModules,
  # but recursively descends into DIR.
  mapModulesRec = walk (n: path: fn: {${n} = mapModulesRec path fn;});

  # dir :: listOf string
  #
  # Every module path under DIR, recursively: at each level, the files
  # mapModules would take, plus any directory holding a default.nix (as the
  # directory, which import resolves to that file).
  modulePaths = dir: let
    dir' = toString dir;
    entries = readDir dir';
    subdirs = filter (n: entries.${n} == "directory" && !(hasPrefix "_" n)) (attrNames entries);
  in
    attrValues (mapModules dir' id) ++ concatMap (n: modulePaths "${dir'}/${n}") subdirs;

  # dir -> fn :: listOf any
  #
  # Returns a list of all module paths under DIR, mapped by FN.
  mapModulesRec' = dir: fn: map fn (modulePaths dir);

  # dir :: attrs
  #
  # Every host under DIR as { <name> = { path, config }; }, where config is the
  # host's unapplied module function. mkFlake applies it (see lib/nixos.nix), so
  # a host can be inspected without being evaluated into a NixOS system.
  mapHosts = dir:
    mapModules dir (path: {
      inherit path;
      config = import path;
    });
}
===
config/nvim/after:
compiler
ftplugin
lsp

config/nvim/after/lsp:
actionlint.lua
api-linter.lua
bash-language-server.lua
biome.lua
black.lua
buf-linter.lua
buf.lua
ccls.lua
clangd.lua
clojure_lsp.lua
deadnix.lua
docker-langserver.lua
eslint.lua
fish_indent.lua
fish.lua
flake8.lua
gofmt.lua
goimports.lua
golangci-lint.lua
gopls.lua
goreturns.lua
hadolint.lua
hls.lua
isort.lua
jedi.lua
luacheck.lua
lua-language-server.lua
markdownlint-cli2.lua
markdown-oxide.lua
marksman.lua
mypy.lua
nixd.lua
prettier.lua
protols.lua
pylint.lua
pylsp.lua
pyrefly.lua
pyre.lua
pyright.lua
qmlls.lua
ruff.lua
rust-analyzer.lua
shellcheck.lua
shfmt.lua
statix.lua
stylua.lua
terraform-ls.lua
terraform.lua
texlab.lua
tinymist.lua
ty.lua
typescript-language-server.lua
vim-language-server.lua
vtsls.lua
yaml-language-server.lua
zls.lua
===
-- Minimal init for the test suite, run through the `test*` targets in the
-- Makefile, e.g.
--
--   nvim --clean --headless -u tests/minimal_init.lua \
--     +"PlenaryBustedDirectory tests { minimal_init = 'tests/minimal_init.lua' }"
--
-- Specs live under `tests/plugin` (builtin plugins), `tests/utils` (utility
-- modules), and `tests/thirdparty`/`tests/e2e` once those exist.

local tests_dir =
  vim.fn.fnamemodify(debug.getinfo(1, 'S').source:sub(2), ':p:h')
local root_dir = vim.fn.fnamemodify(tests_dir, ':h')

-- plenary provides the busted runner and luassert. It is managed by
-- `vim.pack` like any other third-party plugin of this config, see
-- `nvim-pack-lock.json`.
local plenary_dir =
  vim.fs.joinpath(vim.fn.stdpath('data'), 'site/pack/core/opt/plenary.nvim')
if vim.fn.isdirectory(plenary_dir) == 0 then
  error(
    ('plenary.nvim not found in %s, install plugins first'):format(plenary_dir)
  )
end

vim.o.swapfile = false
-- Don't read or write ShaDa, the busted runner spawns one nvim per spec file
-- and concurrent access to the same ShaDa file makes `:edit` fail with E576
vim.o.shadafile = 'NONE'

-- Keep only the parts of 'runtimepath' that belong to the nvim installation
-- (its runtime and bundled tree-sitter parsers), this config and plenary: the
-- busted runner spawns the spec processes without `--clean`, so the default
-- 'runtimepath' also contains the user's runtime and the `after` directory of
-- this config, whose ftplugins interfere with the specs
local install_dir = vim.fn.fnamemodify(vim.env.VIMRUNTIME, ':h:h:h')
local rtp = { plenary_dir, root_dir }
for _, dir in ipairs(vim.api.nvim_list_runtime_paths()) do
  if vim.startswith(dir, install_dir .. '/') then
    table.insert(rtp, dir)
  end
end
vim.opt.rtp = rtp
-- Keep the packages bundled with the installation (netrw and friends), but no
-- packages from the user's data directory
vim.opt.packpath = { vim.env.VIMRUNTIME }

-- Make test helpers requirable from specs, e.g. `require('helpers')`
package.path = table.concat({
  vim.fs.joinpath(tests_dir, '?.lua'),
  vim.fs.joinpath(tests_dir, '?/init.lua'),
assets
helpers
minimal_init.lua
plugin
utils


---

## Assistant

_Thinking:_

We need plan. Let's understand what user means: "Wrap @config/nvim/ in a way I can run it from any setup using 'nix run' or 'nix shell'." Likely add a package, e.g. `packages/nvim.nix` (or `neovim-config`), that produces a wrapper around nightly neovim with config bundled and perhaps plugins? They want to use from any setup: perhaps `nix run github:gersonfaneto/Magi#nvim` gives their neovim with config and all deps without needing Magi dotfiles installed. And `nix shell ...#nvim` maybe? `nix run` runs executable; `nix shell` puts into shell environment. Need decide package name, what it bundles (config only vs config + plugins + runtime deps/LSP etc.), plugin handling, how config is loaded without setting VIMINIT (comment says wrappers with VIMINIT break config). Could use NVIM_APPNAME? Or wrapper with `-u`? Need account that config references stdpath('config') for specs dir, and expects full tree. Neovim supports `XDG_CONFIG_HOME` wrapper with isolated config? Or use `NVIM_APPNAME` pointing to config directory? Actually nvim looks config at `$XDG_CONFIG_HOME/nvim/init.lua`; if NVIM_APPNAME=foo, `$XDG_CONFIG_HOME/foo/init.lua`. Package's config in store path `$out/share/nvim` cannot be directly as XDG_CONFIG_HOME because would need nvim/init.lua, actual path can be `$out/share/nvim` with `nvim` symlink? Setting XDG_CONFIG_HOME overrides user's config and influences other programs only child nvim process. Better wrapper can set NVIM_APPNAME? stdpath('config') still needs XDG_CONFIG_HOME/nvim or ... NVIM_APPNAME=nvim-magi with XDG_CONFIG_HOME=$out/share? But wrapper overriding XDG_CONFIG_HOME affects all XDG config lookups in nvim (e.g. user config? but config package should standalone; XDG_DATA_HOME? no, only config home passed or XDG_CONFIG_HOME could override other apps inside nvim e.g. git? It will be set for nvim process and children, potentially undesirable). Alternative: stdpath config can be influenced solely with `NVIM_APPNAME` and `XDG_CONFIG_HOME` must point to parent. Could place config in `$out/etc/xdg/nvim` and wrapper sets `XDG_CONFIG_HOME=$out/etc/xdg`; then system/user config not loaded—that's likely intended "run it from any setup". But plugin data goes to user's data dir under NVIM_APPNAME? If keep appname nvim, plugin installs into `~/.local/share/nvim/site/pack/core/opt` shared with existing user nvim. Could set NVIM_APPNAME to `magi-nvim` to isolate data/state/cache. Then config path is XDG_CONFIG_HOME/magi-nvim. Could make `$out/etc/xdg/magi-nvim` symlink/store of config. Wrapper sets both `XDG_CONFIG_HOME=$out/etc/xdg` and `NVIM_APPNAME=magi-nvim`. But then `stdpath('config')` is store path and read-only; config only writes to data/state/cache. Any config runtime writes into config? Need search for write to stdpath config. Also LSP config files in after/lsp load from runtime config. Fine.

Alternative use `nvim --cmd "set rtp..."`? Actually Neovim init file can be sourced with `-u $out/share/nvim/init.lua`; stdpath config remains user config but `-u` skips user's init? Let's recall: `-u {vimrc}` uses file as init; does it change stdpath('config')? No, stdpath config remains. The config uses stdpath('config') to locate specs dir, so would break unless config altered. Could modify config's pack.lua to locate specs dir based on init.lua's debug source / runtimepath rather than stdpath config? But also im backends uses stdpath config. Also builtin module path M.path(spec) returns stdpath('config'), supposed to point to config root so lua modules in config load? Wait when builtin plugins spec path = stdpath('config') and packadd? No is_builtin doesn't packadd; require builtin_module. But other relative resource paths maybe use stdpath config. Could add env var override for config root? That changes config. Or wrapper creates runtime directory with config symlinked and sets XDG_CONFIG_HOME.

Also plugins: currently vim.pack fetches from GitHub at first launch with prompt. For a standalone package from any setup, should plugins be pre-fetched/bundled into store? Running it would still need network first launch and build toolchains (cargo for blink, npm for markdown-preview, gcc for treesitter). The existing NixOS module installs dependencies globally but relies on online plugin installation. For "nix run/nix shell" maybe expectation is config environment can boot with plugins, possibly preinstalled via Nix. Need decide. Let's inspect git history/issues or README maybe there is design pattern. Also lib/mkFlake packages and how nightly neovim package is accessed from a package (it's a flake input, packages are callPackage'd; packages list has `self`? Need package fn args passed by mkFlake. Let's inspect lib/*.nix.

**Tool: shell**

**Input:**
```json
{
  "command": "cat lib/default.nix; ls lib; for f in lib/*.nix; do echo ==$f; head -120 $f; done"
}
```

{
  lib,
  pkgs ? throw "this lib has no package set; use self.lib from a host",
  ...
}: let
  inherit (builtins) intersectAttrs functionArgs foldl';
  inherit (lib) attrsToList attrValues recursiveUpdate;

  # mapModules gets special treatment because it's needed early!
  inherit (modules) mapModules;
  modules = import ./modules.nix {inherit lib;};

  # I embrace the callPackage pattern for lib/*.nix modules. I.e. Their
  # arguments are dynamically passed as they are loaded, drawn from a running
  # list of loaded lib/*.nix modules (plus the nixpkgs 'lib' passed to this
  # module and the whole set altogether).
  libConcat = a: b:
    a
    // {
      ${b.name} = b.value (intersectAttrs (functionArgs b.value) (a // {inherit lib pkgs;}));
    };
  libModules = mapModules ./. import;
  libs =
    foldl' libConcat
    {
      inherit lib pkgs;
      self = libs;
    }
    (attrsToList libModules);
in
  # The flattened tree makes the namespaced endpoints optional, and namespaces
  # stay useful for inherit'ed let-bindings.
  libs // (foldl' recursiveUpdate {} (attrValues libs))
debug.nix
default.nix
magi
modules.nix
nixos.nix
options.nix
pkgs.nix
zsh
==lib/debug.nix
{lib, ...}:
with builtins;
with lib; rec {
  inspect = fn: val: traceSeqN 10 (fn val) val;
}
==lib/default.nix
{
  lib,
  pkgs ? throw "this lib has no package set; use self.lib from a host",
  ...
}: let
  inherit (builtins) intersectAttrs functionArgs foldl';
  inherit (lib) attrsToList attrValues recursiveUpdate;

  # mapModules gets special treatment because it's needed early!
  inherit (modules) mapModules;
  modules = import ./modules.nix {inherit lib;};

  # I embrace the callPackage pattern for lib/*.nix modules. I.e. Their
  # arguments are dynamically passed as they are loaded, drawn from a running
  # list of loaded lib/*.nix modules (plus the nixpkgs 'lib' passed to this
  # module and the whole set altogether).
  libConcat = a: b:
    a
    // {
      ${b.name} = b.value (intersectAttrs (functionArgs b.value) (a // {inherit lib pkgs;}));
    };
  libModules = mapModules ./. import;
  libs =
    foldl' libConcat
    {
      inherit lib pkgs;
      self = libs;
    }
    (attrsToList libModules);
in
  # The flattened tree makes the namespaced endpoints optional, and namespaces
  # stay useful for inherit'ed let-bindings.
  libs // (foldl' recursiveUpdate {} (attrValues libs))
==lib/modules.nix
{lib}: let
  inherit (builtins) attrValues readDir pathExists;
  inherit
    (lib)
    attrNames
    concatMap
    concatMapAttrs
    filter
    hasPrefix
    hasSuffix
    id
    removeSuffix
    ;

  # The rule every walker shares for a plain file: only .nix files count, minus
  # default.nix (a directory's own entry point, taken as the directory) and
  # flake.nix (never a module).
  isModuleFile = n: v: v == "regular" && n != "default.nix" && n != "flake.nix" && hasSuffix ".nix" n;

  # Walks DIR one level deep and returns { <name> = ...; }, dropping the ".nix"
  # suffix from file names. Module files are mapped through FN; directories are
  # mapped through ONDIR. Skip files/dirs prefixed with '_'.
  walk = onDir: dir: fn: let
    dir' = toString dir;
  in
    concatMapAttrs
    (
      n: v: let
        path = "${dir'}/${n}";
      in
        if hasPrefix "_" n
        then {}
        else if v == "directory"
        then onDir n path fn
        else if isModuleFile n v
        then {${removeSuffix ".nix" n} = fn path;}
        else {}
    )
    (readDir dir');
in rec {
  # dir -> fn :: attrs
  #
  # Maps every module directly under DIR through FN. A directory counts as a
  # module only if it holds a default.nix, in which case FN gets the directory.
  mapModules = walk (
    n: path: fn:
      if pathExists "${path}/default.nix"
      then {${n} = fn path;}
      else {}
  );

  # dir -> fn :: listOf any
  #
  # mapModules, as a list of its values.
  mapModules' = dir: fn: attrValues (mapModules dir fn);

  # dir -> fn :: attrs (attrs (attrs ...))
  #
  # Creates a file tree where each leaf is the result of FN. Like mapModules,
  # but recursively descends into DIR.
  mapModulesRec = walk (n: path: fn: {${n} = mapModulesRec path fn;});

  # dir :: listOf string
  #
  # Every module path under DIR, recursively: at each level, the files
  # mapModules would take, plus any directory holding a default.nix (as the
  # directory, which import resolves to that file).
  modulePaths = dir: let
    dir' = toString dir;
    entries = readDir dir';
    subdirs = filter (n: entries.${n} == "directory" && !(hasPrefix "_" n)) (attrNames entries);
  in
    attrValues (mapModules dir' id) ++ concatMap (n: modulePaths "${dir'}/${n}") subdirs;

  # dir -> fn :: listOf any
  #
  # Returns a list of all module paths under DIR, mapped by FN.
  mapModulesRec' = dir: fn: map fn (modulePaths dir);

  # dir :: attrs
  #
  # Every host under DIR as { <name> = { path, config }; }, where config is the
  # host's unapplied module function. mkFlake applies it (see lib/nixos.nix), so
  # a host can be inspected without being evaluated into a NixOS system.
  mapHosts = dir:
    mapModules dir (path: {
      inherit path;
      config = import path;
    });
}
==lib/nixos.nix
# lib/nixos.nix --- syntax sugar for flakes
#
# This may look a lot like what flake-parts, flake-utils(-plus), and/or digga
# offer. I reinvent the wheel because (besides flake-utils), they are too
# volatile to depend on. They see subtle and unannounced changes, often. Since I
# rely on this flake as a basis for 100+ systems, VMs, and containers, some of
# whom are mission-critical, I'd rather have a less polished API that I fully
# control than a robust one that I cannot predict, for maximum mobility. It's
# also a more valuable learning experience.
{lib}:
with builtins;
with lib; rec {
  # nixosModulesOf :: attrs -> attrs
  nixosModulesOf = inputs: mapAttrs (_: i: i.nixosModules) (filterAttrs (_: i: i ? nixosModules) inputs);

  mkApp = program: {
    # A bare path fails 'nix flake check'; the app schema wants a string.
    program = toString program;
    type = "app";
  };

  # A flake as one system sees it: packages.${system}.foo -> packages.foo.
  forSystem = system: flake:
    flake
    // mapAttrs (_: v: v.${system} or {}) (
      filterAttrs
      (
        n: _:
          elem n [
            "packages"
            "legacyPackages"
            "devShells"
            "apps"
            "checks"
            "formatter"
          ]
      )
      flake
    );

  # The checkout's layout, rooted at DIR. `self` carries these over the store
  # snapshot; the live checkout's are the config.magi.{dir,*Dir} options in
  # modules/magi.nix, since that's the one a host may want somewhere else.
  dirsOf = dir: {
    inherit dir;
    binDir = "${dir}/bin";
    libDir = "${dir}/lib";
    configDir = "${dir}/config";
    modulesDir = "${dir}/modules";
  };

  # The `self` every module gets
  mkMagi = {
    flake,
    system,
    hostDir,
    lib,
  }:
    forSystem system flake
    // {
      inherit hostDir lib;
      inputs = mapAttrs (_: forSystem system) flake.inputs;
      modules = nixosModulesOf flake.inputs;
    };

  mkHostModules = {
    host,
    hostName,
    pkgs,
    extraModules ? [],
  }:
    [
      {
        nixpkgs.pkgs = pkgs;
        networking.hostName = mkDefault hostName;
      }
      ../.
    ]
    ++ (host.imports or [])
    ++ [
      {modules = host.modules or {};}
      (host.config or {})
      (host.hardware or {})
    ]
    ++ extraModules;

  mkFlake = {
    self,
    nixpkgs ? self.inputs.nixpkgs,
    ...
  } @ inputs: {
    apps ? {},
    checks ? {},
    devShells ? {},
    hosts ? {},
    modules ? {},
    overlays ? {},
    packages ? {},
    systems,
    treefmt ? null,
    ...
  } @ flake: let
    mkPkgs = system:
      import nixpkgs {
        inherit system;
        overlays = attrValues overlays;
        config.allowUnfree = true;
      };

    # One package set per system, not one per host. Instantiating nixpkgs is
    # expensive and every host on a system wants the identical set. The
    # fallback covers a host whose system isn't in 'systems'.
    pkgsBySystem = genAttrs systems mkPkgs;
    pkgsFor = system: pkgsBySystem.${system} or (mkPkgs system);

    # `self.{dir,*Dir}` is the store snapshot nix is evaluating; read files
    # through it (readFile, pathExists, import). `config.magi.{dir,*Dir}` is
    # the live checkout, outside the store, for paths that end up in the built
    # system (links, PATH, sourced rc files) so an edit there doesn't wait for
    # a rebuild.
==lib/options.nix
{lib}: let
  inherit (lib) mkOption types;
in rec {
  mkOpt = type: default: mkOption {inherit type default;};

  mkOpt' = type: default: description:
    mkOption {inherit type default description;};

  mkBoolOpt = default:
    mkOption {
      inherit default;
      type = types.bool;
      example = true;
    };
}
==lib/pkgs.nix
# lib/pkgs.nix --- helpers that need a package set
#
# Provides two builders my modules reach for often enough to name. Modules get
# at them through self.lib (flattened) or self.lib.pkgs (namespaced).
{
  lib,
  pkgs,
  ...
}: let
  inherit (builtins) hashString;
  inherit (lib) head optionalAttrs toList;
in {
  # mkWrapper :: (derivation | listOf derivation) -> string -> derivation
  #
  # Joins PACKAGE, or every derivation in a list of them, into one output that
  # POSTBUILD can wrapProgram. The result is named after the first package.
  mkWrapper = package: postBuild: let
    paths = toList package;
    first = head paths;
  in
    pkgs.symlinkJoin {
      inherit paths postBuild;
      name = "${first.pname or first.name}-wrapped";
      buildInputs = [pkgs.makeWrapper];
    };

  # mkLauncherEntry :: string -> attrs -> derivation
  #
  # A desktop entry for TITLE, meant for a launcher rather than an application
  # menu. The file name is a hash of the title and the command, so two entries
  # that differ in only one of them still get separate files.
  mkLauncherEntry = title: {
    prefix ? "launcher-",
    description ? "",
    icon,
    exec,
    categories ? [],
  }:
    pkgs.makeDesktopItem (
      {
        inherit icon exec categories;
        name = "${prefix}${hashString "md5" "${title}\n${exec}"}";
        desktopName = title;
      }
      // optionalAttrs (description != "") {
        genericName = description;
      }
    );
}


**Tool: shell**

**Input:**
```json
{
  "command": "grep -rn \"writeText\\|writeShell\\|M.config\\|stdpath('config')\\|nvim-pack-lock\\|fs_stat\\|vim.fn.writefile\\|io.open\" config/nvim/lua config/nvim/after config/nvim/autoload config/nvim/plugin 2>/dev/null | head -100; echo ===; ls -la config/nvim; cat config/nvim/.gitignore 2>/dev/null; cat .gitignore 2>/dev/null | head -50"
}
```

config/nvim/lua/minimal/core/autocmds.lua:24:        local stat = vim.uv.fs_stat(args.match)
config/nvim/lua/minimal/core/autocmds.lua:134:      vim.uv.fs_stat(args.file, function(err, stat)
config/nvim/lua/minimal/core/autocmds.lua:588:          -- Don't use async fs_stat and delete the buffer in callback here,
config/nvim/lua/minimal/core/autocmds.lua:591:          if not vim.uv.fs_stat(bufname) then
config/nvim/lua/minimal/core/pack.lua:3:local config_path = vim.fn.stdpath('config') --[[@as string]]
config/nvim/lua/minimal/core/pack.lua:66:if vim.fn.argc(-1) > 0 or not vim.uv.fs_stat(utils.pack.root()) then
config/nvim/lua/minimal/pack/res/nvim-dap/dap/bash.lua:20:M.config = {
config/nvim/lua/minimal/pack/res/nvim-dap/dap/c.lua:17:M.config = {
config/nvim/lua/minimal/pack/res/nvim-dap/dap/go.lua:35:M.config = {
config/nvim/lua/minimal/pack/res/nvim-dap/dap/lua.lua:11:M.config = {
config/nvim/lua/minimal/pack/res/nvim-dap/dap/python.lua:35:M.config = {
config/nvim/lua/minimal/pack/specs/opt/img-clip.lua:142:        local stat = vim.uv.fs_stat(path)
config/nvim/lua/minimal/pack/specs/start/oil.lua:53:              and (vim.uv.fs_stat(bufname) or {}).type ~= 'directory'
config/nvim/lua/minimal/pack/specs/start/oil.lua:385:        vim.uv.fs_stat(
config/nvim/lua/minimal/pack/specs/start/oil.lua:574:        local stat = vim.uv.fs_stat(path)
config/nvim/lua/minimal/pack/specs/start/oil.lua:1420:          vim.uv.fs_stat(path, function(_, stat)
config/nvim/lua/minimal/plugin/im/backends/init.lua:20:  vim.fs.joinpath(vim.fn.stdpath('config'), 'lua/minimal/plugin/im/backends')
config/nvim/lua/minimal/plugin/jupytext.lua:126:  if not vim.uv.fs_stat(cache_dir) and not vim.uv.fs_mkdir(cache_dir, 511) then
config/nvim/lua/minimal/plugin/jupytext.lua:149:  if not fs.is_empty(ipynb) and not vim.uv.fs_stat(md) then
config/nvim/lua/minimal/plugin/jupytext.lua:175:  if not vim.uv.fs_stat(md) then
config/nvim/lua/minimal/plugin/lsp-commands.lua:468:        if not vim.uv.fs_stat(basedir) then
config/nvim/lua/minimal/plugin/session.lua:173:  if not vim.uv.fs_stat(session) then
config/nvim/lua/minimal/plugin/z.lua:180:    vim.uv.fs_stat(path, function(_, stat)
config/nvim/lua/minimal/utils/cmd.lua:17:    if type(val) == 'string' and vim.uv.fs_stat(val_expanded) then
config/nvim/lua/minimal/utils/fs.lua:91:  local file = io.open(path, 'r')
config/nvim/lua/minimal/utils/fs.lua:104:  local file = io.open(path, 'w')
config/nvim/lua/minimal/utils/fs.lua:117:  local stat = vim.uv.fs_stat(path)
config/nvim/lua/minimal/utils/lsp.lua:42:  if config.buf_support == false and not vim.uv.fs_stat(bufname) then
config/nvim/lua/minimal/utils/pack.lua:112:    return vim.fn.stdpath('config') --[[@as string]]
config/nvim/lua/minimal/utils/pack.lua:332:  local stat = vim.uv.fs_stat(path)
config/nvim/after/lsp/lua-language-server.lua:8:    if vim.uv.fs_stat(path) then
config/nvim/after/lsp/markdownlint-cli2.lua:4:if (vim.uv.fs_stat(vim.fs.normalize(config_file)) or {}).type == 'file' then
config/nvim/after/lsp/pyre.lua:55:    if vim.uv.fs_stat(wm_config) then
===
total 72
drwxr-xr-x. 1 gerson gerson   318 Dec 22 19:38 .
drwxr-xr-x. 1 gerson gerson   406 Dec 22 19:38 ..
drwxr-xr-x. 1 gerson gerson    38 Dec 22 19:38 after
-rw-r--r--. 1 gerson gerson  6588 Dec 22 19:38 AGENTS.md
drwxr-xr-x. 1 gerson gerson     4 Dec 22 19:38 autoload
drwxr-xr-x. 1 gerson gerson    22 Dec 22 19:38 colors
drwxr-xr-x. 1 gerson gerson    20 Dec 22 19:38 compiler
-rw-r--r--. 1 gerson gerson    86 Dec 22 19:38 .editorconfig
drwxr-xr-x. 1 gerson gerson    24 Dec 22 19:38 indent
-rw-r--r--. 1 gerson gerson  1312 Dec 22 19:38 init.lua
drwxr-xr-x. 1 gerson gerson    14 Dec 22 19:38 lua
-rw-r--r--. 1 gerson gerson   257 Dec 22 19:38 .luacheckrc
-rw-r--r--. 1 gerson gerson   640 Dec 22 19:38 .luarc.json
-rw-r--r--. 1 gerson gerson   933 Dec 22 19:38 Makefile
-rw-r--r--. 1 gerson gerson  6945 Dec 22 19:38 nvim-pack-lock.json
drwxr-xr-x. 1 gerson gerson    16 Dec 22 19:38 queries
-rw-r--r--. 1 gerson gerson 32359 Dec 22 19:38 README.md
drwxr-xr-x. 1 gerson gerson    68 Dec 22 19:38 spell
-rw-r--r--. 1 gerson gerson   109 Dec 22 19:38 .stylua.toml
drwxr-xr-x. 1 gerson gerson    12 Dec 22 19:38 syntax
drwxr-xr-x. 1 gerson gerson    80 Dec 22 19:38 tests
/build/
/result
*.zwc
*.janet.tested

# Built on demand by config/claude/scripts/ensure-reference-*.zsh
/config/claude/data/refs/*
!/config/claude/data/refs/README.md
/config/claude/data/repo/

# Symlinked in by nixos modules
*.meta.lua

# Local plugin install artifacts (npm), not part of the dotfiles tree.
/config/opencode/node_modules

# Hosts are a whitelist: only melchior is tracked. Scaffold new ones with
# `nix run .#install` (see hosts/README.md) and commit them when they're
# worth keeping.
/hosts/*
!/hosts/melchior/
!/hosts/README.md

# Python bytecode from running the theme checks locally.
__pycache__/
*.pyc


**Tool: shell**

**Input:**
```json
{
  "command": "grep -rn \"vim.pack\\|nvim-pack-lock\\|plugin\" README.md config/nvim/README.md | head -50; echo ===; git log --oneline -20; echo ===; grep -rn \"packages\\.\" test lib modules | head -80"
}
```

config/nvim/README.md:46:  - [Managing Plugins with Groups](#managing-plugins-with-groups)
config/nvim/README.md:60:  - [Default Plugins of Choice](#default-plugins-of-choice)
config/nvim/README.md:61:    - [Third Party Plugins](#third-party-plugins)
config/nvim/README.md:62:    - [Builtin Plugins](#builtin-plugins)
config/nvim/README.md:70:  - Builtin `vim.pack()` as plugin manager
config/nvim/README.md:71:  - Manage each plugin in separate files under
config/nvim/README.md:75:  - [winbar](lua/minimal/plugin/winbar)
config/nvim/README.md:76:  - [statusline](lua/minimal/plugin/statusline.lua)
config/nvim/README.md:77:  - [statuscolumn](lua/minimal/plugin/statuscolumn.lua)
config/nvim/README.md:79:  - [intro message](lua/minimal/plugin/intro.lua)
config/nvim/README.md:316:   third-party plugins, press `y` to install, `n` to skip, `never` to skip and
config/nvim/README.md:319:   The suggestion is to use `n` to skip installing plugins on first launch,
config/nvim/README.md:321:   your needs, you can choose whether to install third-party plugins later
config/nvim/README.md:324:   **Some notes about third-party plugins**
config/nvim/README.md:326:   Installing third-party plugins is known to cause issues in some cases,
config/nvim/README.md:329:   1. Partially cloned plugins and missing dependencies due to slow network
config/nvim/README.md:331:   2. Building failure especially for plugins like [telescope-fzf-native.nvim](https://github.com/nvim-telescope/telescope-fzf-native.nvim)
config/nvim/README.md:334:   3. Treesitter plugins can easily cause issues if you are on a different
config/nvim/README.md:340:   1. Ensure you have a fast network before installing third-party plugins
config/nvim/README.md:344:      [lua/minimal/plugins](lua/minimal/plugins)
config/nvim/README.md:408:├── plugin                      # custom plugins
config/nvim/README.md:409:├── ftplugin                    # custom filetype plugins
config/nvim/README.md:416:│   │   └── pack.lua            # load and manage 3rd-party plugin specs with `vim.pack`
config/nvim/README.md:417:│   ├── pack                    # 3rd-party plugin specs and configs
config/nvim/README.md:418:│   │   ├── specs               # specs for installing and configuring plugins, see `vim.pack.Spec`
config/nvim/README.md:420:│   ├── plugin                  # the actual implementation of custom lua plugins
config/nvim/README.md:429:To install plugin `foo`, just create a new file `foo.lua` under
config/nvim/README.md:439:Notice that the `start` and `opt` directories only controls when a plugin spec
config/nvim/README.md:440:is required and manged by `vim.pack`, this is different from plugin's actual
config/nvim/README.md:441:loading time. A plugin can be managed on startup but lazy-loaded, see
config/nvim/README.md:465:- `$NVIM_NO3RD`: disable third-party plugins if set
config/nvim/README.md:476:corresponding plugin keymaps.
config/nvim/README.md:500:- [lua/minimal/plugin/lsp.lua](lua/minimal/plugin/lsp.lua) for custom lsp setups
config/nvim/README.md:502:- `lsp.lua` files under [after/ftplugin](after/ftplugin) for language servers
config/nvim/README.md:522:a different set of plugins when neovim is launched by VSCode, relevant code is
config/nvim/README.md:523:in [autoload/plugin/vscode.vim](autoload/plugin/vscode.vim) and
config/nvim/README.md:542:- Jupyter Notebook integration using [jupytext](lua/minimal/plugin/jupytext.lua) and [molten-nvim](https://github.com/benlubas/molten-nvim)<br>
config/nvim/README.md:560:See [`nvim-pack-lock.json`](nvim-pack-lock.json).
config/nvim/README.md:564:- [colorcolumn](lua/minimal/plugin/colorcolumn.lua)
config/nvim/README.md:567:- [expandtab](lua/minimal/plugin/expandtab.lua)
config/nvim/README.md:570:- [im](lua/minimal/plugin/im.lua)
config/nvim/README.md:572:- [jupytext](lua/minimal/plugin/jupytext.lua)
config/nvim/README.md:576:- [intro](lua/minimal/plugin/intro.lua)
config/nvim/README.md:578:- [lsp-commands](lua/minimal/plugin/lsp-commands.lua)
config/nvim/README.md:580:- [readline](lua/minimal/plugin/readline.lua)
config/nvim/README.md:582:- [statuscolumn](lua/minimal/plugin/statuscolumn.lua)
config/nvim/README.md:584:- [statusline](lua/minimal/plugin/statusline.lua)
config/nvim/README.md:586:- [tabline](lua/minimal/plugin/tabline.lua)
config/nvim/README.md:589:- [tabout](lua/minimal/plugin/tabout.lua)
config/nvim/README.md:591:- [term](lua/minimal/plugin/term.lua)
===
b06e48e X
1069054 X
fd5f28b X
a7d5ae3 X
66d910d X
f3bdfbe Ready... Set... GO!
===
test/nixos/modules/editors-vim.nix:154:    expr = elem flake.inputs."neovim-nightly".packages.${system}.neovim on.user.packages;
lib/nixos.nix:22:  # A flake as one system sees it: packages.${system}.foo -> packages.foo.
lib/nixos.nix:162:        mapAttrs (_: v: pkgs.callPackage v ({self = self.packages.${system};} // extraArgs)) packageAttrs
modules/agenix.nix:60:        exec ${self.inputs.agenix.packages.default}/bin/agenix "''${ARGS[@]}"
modules/apps/flatpak.nix:76:    # Uninstall unused/unneeded packages. Only on a system GC: removals are
modules/apps/term/foot.nix:71:      (key: nameValuePair ".config/foot/themes/${key}.ini" {source = "${self.packages.theme-palettes}/foot/${key}.ini";})
modules/dev/php.nix:58:        php.packages.composer
modules/dev/php.nix:59:        php.packages.php-cs-fixer
modules/dev/php.nix:60:        php.packages.php-codesniffer
modules/dev/php.nix:61:        php.packages.psalm
modules/editors/vim.nix:20:  neovimNightly = self.inputs."neovim-nightly".packages.neovim;
modules/games/emulators.nix:151:      EDEN = self.packages.eden-nightly;
modules/games/emulators.nix:185:  esde = mkWrapper self.packages.es-de ''
modules/profiles/role/server.nix:42:      kernelPackages = mkForce pkgs.linuxKernel.packages.linux_6_12;
modules/shell/scripts.nix:94:        self.packages.fself
modules/shell/scripts.nix:95:        self.packages.pkg2zip
modules/shell/scripts.nix:96:        self.packages.psxtract
modules/shell/scripts.nix:97:        self.packages.rom-patcher
modules/wm/palette.nix:26:  palettes = self.packages.theme-palettes;
modules/magi.nix:18:  magiPkg = self.packages.magi;


---

## Assistant

_Thinking:_

We should inspect test/nixos/modules/editors-vim.nix, and plugins install mechanism plus lock format. Also check whether vim.pack supports offline/local plugins? Config specs all use Github URLs, lock file used by vim.pack maybe vim.pack reads nvim-pack-lock.json from stdpath config? Need know Neovim 0.13 vim.pack API. The package would likely use a Nix derivation that fetches all locked plugins into data/site/pack/core/opt. But spec src URLs and versions still vim.pack manages via lock. Can vim.pack use existing plugin directories without network? Maybe if plugins exist it recognizes them? Need check Neovim runtime vim.pack docs, maybe available in repo or system. Let's see nvim available? Use rg? Offline docs in config/claude/data/refs maybe. Let's check.

**Tool: shell**

**Input:**
```json
{
  "command": "cat test/nixos/modules/editors-vim.nix; echo ===; cat .config/nvim/nvim-pack-lock.json 2>/dev/null | head -5; find config/claude/data/refs -maxdepth 3 -type f | head; ls config/claude/data/refs 2>/dev/null"
}
```

# test/nixos/modules/editors-vim.nix --- tests for modules/editors/vim.nix
#
# config/nvim is Nyx's vim.pack tree (lua/minimal/*, after/lsp/*). It discovers
# plugin specs via stdpath('config')/lua/..., so the module must link the whole
# tree onto stdpath -- a single-file init.lua shim would break spec collection.
# The suite pins the link shape, the runtime closure, and the theme handoff.
{
  evalConfig,
  lib,
  pkgs,
  flake,
  system,
  ...
}:
with lib; let
  on = evalConfig [{modules.editors.vim.enable = true;}];
  off = evalConfig [{modules.editors.vim.enable = false;}];
  nf = evalConfig [
    {
      modules.editors.vim.enable = true;
      modules.editors.vim.nerdFonts = true;
    }
  ];

  names = map (p: toLower (p.pname or p.name or "")) on.user.packages;
  has = name: any (n: n == name || hasPrefix "${name}-" n) names;
  neovims =
    filter
    (
      p: (toLower (p.pname or "")) == "neovim" || hasPrefix "neovim-" (toLower (p.name or ""))
    )
    on.user.packages;
in {
  # The full tree lives on the live checkout, editable without a rebuild.
  testNvimIsLinkedWholeFromDotfiles = let
    link = on.home.configLink.nvim or null;
  in {
    expr = {
      link = link;
      live = link != null && hasSuffix "/config/nvim" link;
      noShim = !(on.home.configFile ? "nvim/init.lua");
    };
    expected = {
      link = on.magi.configDir + "/nvim";
      live = true;
      noShim = true;
    };
  };

  # Nothing linked when disabled.
  testDisabledLinksNothing = let
    links = filterAttrs (n: _: hasPrefix "nvim" n) off.home.configLink;
  in {
    expr = links;
    expected = {};
  };

  # vim.pack + fzf-lua + treesitter + builds + curated LSP set.
  testRuntimeClosureCoversNyxDeps = {
    expr = map has [
      "neovim"
      "fzf"
      "fd"
      "ripgrep"
      "gcc"
      "gnumake"
      "cargo"
      "rustc"
      "nodejs"
      "luacheck"
      "stylua"
      "bash-language-server"
      "lua-language-server"
      "efm-langserver"
      "nixd"
      "nixfmt"
      "statix"
      "deadnix"
      "jq"
      "marksman"
      "yaml-language-server"
      "ruff"
      "pyright"
      "gopls"
      "rust-analyzer"
      "clang-tools"
      "shellcheck"
      "shfmt"
      "xclip"
      "imagemagick"
    ];
    expected = map (_: true) (lib.range 1 30);
  };

  # The pipeline registers generated.lua in nvim's site dir for schemes without
  # a curated colorscheme; curated schemes still come from config/nvim/colors
  # and the everforest/gruvbox-material plugins.
  testNvimRegistersGeneratedTemplate = {
    expr = let
      t = on.modules.wm.theme.files.nvim;
    in {
      registered = on.modules.wm.theme.files ? nvim;
      generated = hasSuffix "/nvim/site/colors/ink.lua" t.output_path;
      notInCheckout = !(hasPrefix "${on.magi.dir}/" t.output_path);
    };
    expected = {
      registered = true;
      generated = true;
      notInCheckout = true;
    };
  };

  # vim/v aliases survive the port.
  testShellAliasesSurvive = {
    expr = {
      vim = on.environment.shellAliases.vim or null;
      v = on.environment.shellAliases.v or null;
    };
    expected = {
      vim = "nvim";
      v = "nvim";
    };
  };

  # $NVIM_NF only when opted in; config/nvim checks for its presence.
  testNerdFontsOptIn = {
    expr = {
      enabled = nf.environment.sessionVariables.NVIM_NF or null;
      default = on.environment.sessionVariables.NVIM_NF or null;
    };
    expected = {
      enabled = "1";
      default = null;
    };
  };

  # Exactly one neovim, and it's the nightly wrap -- not nixpkgs stable.
  # (Relational, so `nix flake update` on either input can't break it.)
  testNeovimIsNightlyNotStable = {
    expr = {
      count = length neovims;
      differs = map (p: (p.version or "unknown") != pkgs.neovim.version) neovims;
    };
    expected = {
      count = 1;
      differs = [true];
    };
  };

  # The neovim must be the input's package itself, not a wrapNeovimUnstable
  # product: the wrapper exports VIMINIT at its generated init, and any set
  # VIMINIT makes nvim skip ~/.config/nvim/init.lua ($MYVIMRC stays empty).
  testNeovimIsUnwrappedInput = {
    expr = elem flake.inputs."neovim-nightly".packages.${system}.neovim on.user.packages;
    expected = true;
  };
}
===
config/claude/data/refs/README.md
README.md


**Tool: shell**

**Input:**
```json
{
  "command": "grep -rn \"nvim-pack-lock\\|vim.pack\" config/nvim tests lib test modules | head -100; echo ===; grep -n \"pack\" config/nvim/lua/minimal/core/pack.lua; grep -rn \"lock\" config/nvim/lua/minimal/core config/nvim/lua/minimal/utils | head -50"
}
```

grep: tests: No such file or directory
config/nvim/AGENTS.md:85:Pitfall: Notice that the `start` and `opt` directories only controls when a plugin spec is required and manged by `vim.pack`, this is different from plugin's actual loading time controlled by `keys`, `cmds`, `events`, `init`, etc.
config/nvim/AGENTS.md:202:Do not add new plugin dependencies without clear justification. Plugin specs reference source repos via HTTPS URLs; lockfile is `nvim-pack-lock.json`. The project targets Neovim nightly (0.13+). Always check `nvim-version.txt` before using bleeding-edge APIs.
config/nvim/README.md:70:  - Builtin `vim.pack()` as plugin manager
config/nvim/README.md:416:│   │   └── pack.lua            # load and manage 3rd-party plugin specs with `vim.pack`
config/nvim/README.md:418:│   │   ├── specs               # specs for installing and configuring plugins, see `vim.pack.Spec`
config/nvim/README.md:440:is required and manged by `vim.pack`, this is different from plugin's actual
config/nvim/README.md:560:See [`nvim-pack-lock.json`](nvim-pack-lock.json).
config/nvim/lua/minimal/core/keymaps.lua:562:    map('n', '<Leader>Pu', vim.pack.update, { desc = 'Update plugins' })
config/nvim/lua/minimal/core/keymaps.lua:564:      vim.pack.update(nil, { target = 'lockfile' })
config/nvim/lua/minimal/core/keymaps.lua:569:        .iter(vim.pack.get())
config/nvim/lua/minimal/core/keymaps.lua:580:            vim.pack.del({ choice })
config/nvim/lua/minimal/utils/pack.lua:53:---@class minimal.pack.structured_spec : vim.pack.Spec
config/nvim/lua/minimal/utils/pack.lua:56:---@alias minimal.pack.spec string|minimal.pack.structured_spec|vim.pack.Spec
config/nvim/lua/minimal/utils/pack.lua:392:local pack_add = vim.pack.add
config/nvim/lua/minimal/utils/pack.lua:398:---Wrapper of `vim.pack.add()` that handles lazy-loading, dependencies, etc.
config/nvim/lua/minimal/utils/pack.lua:433:  -- `vim.pack.add()` throws error if previous confirm is denied
config/nvim/tests/minimal_init.lua:15:-- `vim.pack` like any other third-party plugin of this config, see
config/nvim/tests/minimal_init.lua:16:-- `nvim-pack-lock.json`.
test/nixos/modules/editors-vim.nix:3:# config/nvim is Nyx's vim.pack tree (lua/minimal/*, after/lsp/*). It discovers
test/nixos/modules/editors-vim.nix:58:  # vim.pack + fzf-lua + treesitter + builds + curated LSP set.
modules/editors/vim.nix:14:  # Nightly (0.13+) for config/nvim's vim.pack + latest APIs. Taken as a
modules/editors/vim.nix:95:    # take effect without a rebuild. Nyx uses native vim.pack with
===
5:  vim.fs.joinpath(config_path, 'lua/minimal/pack/specs/start')
7:  vim.fs.joinpath(config_path, 'lua/minimal/pack/specs/opt')
10:---@return minimal.pack.spec[]
12:  local specs = {} ---@type minimal.pack.spec[]
13:  local namespace = 'minimal.pack.specs.' .. vim.fs.basename(path)
21:---@param spec minimal.pack.spec
24:  return utils.pack.is_builtin(spec)
27:---@param specs minimal.pack.spec[]
29:---@return minimal.pack.spec[]
37:local specs_opt ---@type minimal.pack.spec[]?
39:---@return minimal.pack.spec[]
49:utils.pack.add(filter_specs(specs_start, true))
52:  'minimal.pack.load_builtin_opt',
54:    utils.pack.add(filter_specs(get_specs_opt(), true))
66:if vim.fn.argc(-1) > 0 or not vim.uv.fs_stat(utils.pack.root()) then
67:  utils.pack.add(
75:utils.pack.add(specs_start_external)
78:  'minimal.pack.load_external_opt',
80:    utils.pack.add(filter_specs(get_specs_opt(), false))
85:  'minimal.pack.load_external_opt',
87:    utils.pack.add(filter_specs(get_specs_opt(), false))
config/nvim/lua/minimal/core/opts.lua:55:vim.opt.foldopen:remove('block') -- make `{`/`}` skip over folds
config/nvim/lua/minimal/core/opts.lua:108:  'i-c-ci-ve:blinkoff500-blinkon500-block-TermCursor',
config/nvim/lua/minimal/core/opts.lua:109:  'n-v:block-Curosr/lCursor',
config/nvim/lua/minimal/core/keymaps.lua:564:      vim.pack.update(nil, { target = 'lockfile' })
config/nvim/lua/minimal/core/keymaps.lua:565:    end, { desc = 'Restore plugins according to lockfile' })
config/nvim/lua/minimal/utils/ctx.lua:28:---Returns whether the cursor is in a code block
config/nvim/lua/minimal/utils/ctx.lua:30:function M.in_codeblock()
config/nvim/lua/minimal/utils/ctx.lua:36:    return syn.find_group({ 'CodeBlock' }) ~= nil
config/nvim/lua/minimal/utils/snip/conds.lua:34:        --   the result as-is. Examples: `in_mathzone()`, `in_codeblock()`
config/nvim/lua/minimal/utils/snip/conds.lua:53:M.in_codeblock = utils.ctx.in_codeblock
config/nvim/lua/minimal/utils/snip/snips.lua:58:  -- After text block
config/nvim/lua/minimal/utils/static/icons/_icons.lua:29:    BlockMappingPair    = 'Blk ',
config/nvim/lua/minimal/utils/static/icons/_icons_nf.lua:29:    BlockMappingPair    = '󰅩 ',


**Tool: shell**

**Input:**
```json
{
  "command": "which nvim || true; nvim --version 2>/dev/null | head -5 || true; find /nix/store -maxdepth 1 -name '*neovim*' 2>/dev/null | head"
}
```

/usr/bin/nvim
NVIM v0.13.0
Build type: RelWithDebInfo
LuaJIT 2.1.1767980792
Run "nvim -V1 -v" for more info


---

## Assistant

_Thinking:_

We need clarify user's desired scope? We can form plan and ask key questions perhaps. But we should investigate possibilities to propose robust plan. Let's inspect nvim 0.13 vim.pack docs locally.

**Tool: shell**

**Input:**
```json
{
  "command": "nvim --headless +'lua print(vim.inspect(vim.pack))' +qa 2>&1 | head -100; echo ===; grep -n \"pack\" /usr/share/nvim/runtime/doc/pack.txt 2>/dev/null | head; ls /usr/share/nvim/runtime/lua/vim/_core 2>/dev/null; grep -rn \"lockfile\\|vim.pack\" /usr/share/nvim/runtime/lua/vim 2>/dev/null | head -50"
}
```

{
  _get_names = <function 1>,
  _plugin_lock_path = "/home/gerson/.config/nvim/nvim-pack-lock.json",
  add = <function 2>,
  del = <function 3>,
  get = <function 4>,
  update = <function 5>
}
===
1:*pack.txt*                            Nvim
11:Using Vim packages                                      *packages*
13:A Vim "package" is a directory that contains |plugin|s.  Compared to normal
14:plugins, a package can...
15:- be downloaded as an archive and unpacked in its own directory, so the files
19:- contain plugins that are automatically loaded on startup ("start" packages,
20:  located in "pack/*/start/*") and ones that are only loaded when needed with
21:  |:packadd| ("opt" packages, located in "pack/*/opt/*").
26:- 2. all "pack/*/start/*" dirs
28:Note that the "pack/*/start/*" paths are not explicitly included in
cmdwin.lua
defaults.lua
editor.lua
ex_cmd.lua
exmode.lua
exrc.lua
help.lua
log.lua
marks.lua
mcursor.lua
options.lua
proc.lua
server.lua
shared.lua
spell.lua
stringbuffer.lua
swapfile.lua
system.lua
table.lua
tag.lua
time.lua
ui2
ui2.lua
ui.lua
util.lua
vimfn.lua
/usr/share/nvim/runtime/lua/vim/_core/ex_cmd.lua:319:  local installed_plugin_names = vim.pack._get_names()
/usr/share/nvim/runtime/lua/vim/_core/ex_cmd.lua:342:    elseif arg == '++lockfile' then
/usr/share/nvim/runtime/lua/vim/_core/ex_cmd.lua:343:      target = 'lockfile'
/usr/share/nvim/runtime/lua/vim/_core/ex_cmd.lua:350:    vim.pack.update(
/usr/share/nvim/runtime/lua/vim/_core/ex_cmd.lua:361:    return { '++lockfile', '++offline' }
/usr/share/nvim/runtime/lua/vim/_core/ex_cmd.lua:363:  return vim.pack._get_names()
/usr/share/nvim/runtime/lua/vim/_core/ex_cmd.lua:385:    plugins = vim.pack._get_names(not eap.bang)
/usr/share/nvim/runtime/lua/vim/_core/ex_cmd.lua:388:    vim.pack.del(plugins, { force = eap.bang, _ex = true })
/usr/share/nvim/runtime/lua/vim/_core/ex_cmd.lua:403:  return vim.pack._get_names(not cmd.bang)
/usr/share/nvim/runtime/lua/vim/_meta/events.lua:57:--- @field spec vim.pack.Spec
/usr/share/nvim/runtime/lua/vim/_meta/options.gen.lua:4910:--- Path of `vim.pack-lockfile`. Must be set before the first usage of any
/usr/share/nvim/runtime/lua/vim/_meta/options.gen.lua:4911:--- `vim.pack` function. Environment variables are expanded `:set_env`.
/usr/share/nvim/runtime/lua/vim/_meta/options.gen.lua:4914:vim.o.packlockfile = "$XDG_CONFIG_HOME/nvim/nvim-pack-lock.json"
/usr/share/nvim/runtime/lua/vim/_meta/options.gen.lua:4915:vim.o.plf = vim.o.packlockfile
/usr/share/nvim/runtime/lua/vim/_meta/options.gen.lua:4916:vim.go.packlockfile = vim.o.packlockfile
/usr/share/nvim/runtime/lua/vim/_meta/options.gen.lua:4917:vim.go.plf = vim.go.packlockfile
/usr/share/nvim/runtime/lua/vim/health/health.lua:293:      'Install a different Nvim package, or rebuild with `CMAKE_BUILD_TYPE=RelWithDebInfo` (CMake) or `-Doptimize=fast` (Zig).',
/usr/share/nvim/runtime/lua/vim/health/health.lua:593:  -- `vim.pack` prefers git 2.36 but tries to work with 2.x.
/usr/share/nvim/runtime/lua/vim/health/health.lua:599:    health.warn('git not available (required by `vim.pack`)')
/usr/share/nvim/runtime/lua/vim/net/_ssh.lua:458:--- `.git/`. Plugins are not copied: the config's plugin manager (e.g. |vim.pack|) installs them.
/usr/share/nvim/runtime/lua/vim/pack/_lsp.lua:84:--- @alias vim.pack.lsp.Position { line: integer, character: integer }
/usr/share/nvim/runtime/lua/vim/pack/_lsp.lua:85:--- @alias vim.pack.lsp.Range { start: vim.pack.lsp.Position, end: vim.pack.lsp.Position }
/usr/share/nvim/runtime/lua/vim/pack/_lsp.lua:86:--- @alias vim.pack.lsp.DocumentLink { range: vim.pack.lsp.Range, target: string }
/usr/share/nvim/runtime/lua/vim/pack/_lsp.lua:95:--- @return vim.pack.lsp.DocumentLink? # A link structure according to the LSP specification
/usr/share/nvim/runtime/lua/vim/pack/_lsp.lua:138:  --- @type vim.pack.lsp.DocumentLink[]
/usr/share/nvim/runtime/lua/vim/pack/_lsp.lua:164:  --- @alias vim.pack.lsp.Symbol {
/usr/share/nvim/runtime/lua/vim/pack/_lsp.lua:167:  ---   range: vim.pack.lsp.Range,
/usr/share/nvim/runtime/lua/vim/pack/_lsp.lua:168:  ---   selectionRange: vim.pack.lsp.Range,
/usr/share/nvim/runtime/lua/vim/pack/_lsp.lua:169:  ---   children: vim.pack.lsp.Symbol[]?,
/usr/share/nvim/runtime/lua/vim/pack/_lsp.lua:176:  --- @return vim.pack.lsp.Symbol?
/usr/share/nvim/runtime/lua/vim/pack/_lsp.lua:197:  --- @return vim.pack.lsp.Symbol[]
/usr/share/nvim/runtime/lua/vim/pack/_lsp.lua:223:--- @alias vim.pack.lsp.CodeActionContext { diagnostics: table, only: table?, triggerKind: integer? }
/usr/share/nvim/runtime/lua/vim/pack/_lsp.lua:225:--- @param params { textDocument: { uri: string }, range: vim.pack.lsp.Range, context: vim.pack.lsp.CodeActionContext }
/usr/share/nvim/runtime/lua/vim/pack/_lsp.lua:255:  plug_data.active = assert(vim.pack.get({ plug_data.name })[1]).active
/usr/share/nvim/runtime/lua/vim/pack/_lsp.lua:262:    vim.pack.update({ plug_data.name }, { force = true, offline = true })
/usr/share/nvim/runtime/lua/vim/pack/_lsp.lua:268:        .. ' Make sure its `vim.pack.add` call is removed from config.'
/usr/share/nvim/runtime/lua/vim/pack/_lsp.lua:274:    vim.pack.del({ plug_data.name }, { force = true })
/usr/share/nvim/runtime/lua/vim/pack/_lsp.lua:300:--- @param params { textDocument: { uri: string }, position: vim.pack.lsp.Position }
/usr/share/nvim/runtime/lua/vim/pack/_lsp.lua:381:  vim.lsp.start({ cmd = cmd, name = 'vim.pack', root_dir = vim.uv.cwd() }, { attach = false })
/usr/share/nvim/runtime/lua/vim/pack/health.lua:6:local function get_lockfile_path()
/usr/share/nvim/runtime/lua/vim/pack/health.lua:7:  return vim.pack._plugin_lock_path or vim.go.packlockfile
/usr/share/nvim/runtime/lua/vim/pack/health.lua:33:  health.start('vim.pack: basics')
/usr/share/nvim/runtime/lua/vim/pack/health.lua:42:  local lockfile_path = get_lockfile_path()
/usr/share/nvim/runtime/lua/vim/pack/health.lua:43:  local has_lockfile = vim.fn.filereadable(lockfile_path) == 1
/usr/share/nvim/runtime/lua/vim/pack/health.lua:46:  if not has_lockfile and not has_plug_dir then
/usr/share/nvim/runtime/lua/vim/pack/health.lua:47:    health.ok('`vim.pack` is not used')
/usr/share/nvim/runtime/lua/vim/pack/health.lua:55:  health.info('Lockfile: ' .. lockfile_path)
/usr/share/nvim/runtime/lua/vim/pack/health.lua:58:  if has_lockfile and has_plug_dir then
/usr/share/nvim/runtime/lua/vim/pack/health.lua:61:    local lockfile_absent = has_lockfile and 'present' or 'absent'
/usr/share/nvim/runtime/lua/vim/pack/health.lua:63:    local msg = ('Lockfile is %s, plugin directory is %s.'):format(lockfile_absent, plug_dir_absent)


**Tool: shell**

**Input:**
```json
{
  "command": "cat config/nvim/lua/minimal/core/keymaps.lua | sed -n '540,600p'; echo ===; grep -rn \"src =\\|src=\" config/nvim/lua/minimal/pack/specs -h | sed -E \"s/.*src['\\\"]?\\s*[:=]\\s*['\\\"]([^'\\\"]+).*/\\1/\" | sort -u | wc -l; grep -rhn \"build\" config/nvim/lua/minimal/pack/specs | head -50"
}
```


    -- Jump to git conflict markers
    -- stylua: ignore start
    map({ 'n', 'x', 'o' }, '[<', function() vim.fn.search('^<\\{7}', 'sb') end, { desc = 'Go to previous git conflict start' })
    map({ 'n', 'x', 'o' }, ']<', function() vim.fn.search('^<\\{7}', 's') end,  { desc = 'Go to next git conflict start' })
    map({ 'n', 'x', 'o' }, '[>', function() vim.fn.search('^>\\{7}', 'sb') end, { desc = 'Go to previous git conflict end' })
    map({ 'n', 'x', 'o' }, ']>', function() vim.fn.search('^>\\{7}', 's') end,  { desc = 'Go to next git conflict end' })
    map({ 'n', 'x', 'o' }, '[x', function() vim.fn.search('^=\\{7}', 'sb') end, { desc = 'Go to previous git conflict mid' })
    map({ 'n', 'x', 'o' }, ']x', function() vim.fn.search('^=\\{7}', 's') end,  { desc = 'Go to next git conflict mid' })
    map({ 'n', 'x', 'o' }, '[|', function() vim.fn.search('^|\\{7}', 'sb') end, { desc = 'Go to previous git conflict base' })
    map({ 'n', 'x', 'o' }, ']|', function() vim.fn.search('^|\\{7}', 's') end,  { desc = 'Go to next git conflict base' })
    -- stylua: ignore end

    -- Fzf keymaps
    map('n', '<Leader>.', '<Cmd>FZF<CR>', { desc = 'Find files' })
    map('n', '<Leader>ff', '<Cmd>FZF<CR>', { desc = 'Find files' })

    -- Nvim's new built-in undotree plugin
    map('n', '<Leader>u', '<Cmd>packadd nvim.undotree|Undotree<CR>', {
      desc = 'Toggle undotree',
    })

    map('n', '<Leader>Pu', vim.pack.update, { desc = 'Update plugins' })
    map('n', '<Leader>Pr', function()
      vim.pack.update(nil, { target = 'lockfile' })
    end, { desc = 'Restore plugins according to lockfile' })
    map('n', '<Leader>Pd', function()
      ---@type string[]
      local plug_src_list = vim
        .iter(vim.pack.get())
        :map(function(data)
          return vim.fs.basename(data.path)
        end)
        :totable()

      vim.ui.select(
        plug_src_list,
        { prompt = 'Plugin to delete: ' },
        function(choice)
          if choice then
            vim.pack.del({ choice })
          end
        end
      )
    end, { desc = 'Delete plugin' })
  end)
)

load.on_events('CmdlineEnter', 'minimal.keymaps.cmdline_abbrevs', function()
  local key = require('minimal.utils.key')

  key.command_map(':', 'lua =')
  key.command_abbrev('man', 'Man')
  key.command_abbrev('tt', 'tab te')
  key.command_abbrev('bt', 'bot te')
  key.command_abbrev('ht', 'hor te')
  key.command_abbrev('vt', 'vert te')
  key.command_abbrev('rm', '!rm')
  key.command_abbrev('mv', '!mv')
  key.command_abbrev('git', '!git')
  key.command_abbrev('tree', '!tree')
===
65
19:    build = string.format(
20:      '%s cargo build --release',
5:    build = 'make install_jsregexp',
5:    build = 'cd app && npm install && cd - && git restore .',
18:    build = function()
49:                buildTarget = 'root',
6:    build = function()
10:    -- starts from a build file when nvim is opened inside a project.


**Tool: shell**

**Input:**
```json
{
  "command": "find config/nvim/lua/minimal/pack/specs -type f | sort; echo ===; grep -rln \"https://github.com\" config/nvim/lua/minimal/pack/specs | wc -l; echo ===; ls config/nvim/colors config/nvim/lua/minimal/plugin"
}
```

config/nvim/lua/minimal/pack/specs/opt/addasync.lua
config/nvim/lua/minimal/pack/specs/opt/blink-cmp.lua
config/nvim/lua/minimal/pack/specs/opt/cellular-automaton.lua
config/nvim/lua/minimal/pack/specs/opt/conjure.lua
config/nvim/lua/minimal/pack/specs/opt/expandtab.lua
config/nvim/lua/minimal/pack/specs/opt/fzf-lua.lua
config/nvim/lua/minimal/pack/specs/opt/gitsigns.lua
config/nvim/lua/minimal/pack/specs/opt/img-clip.lua
config/nvim/lua/minimal/pack/specs/opt/im.lua
config/nvim/lua/minimal/pack/specs/opt/intellij-lsp.lua
config/nvim/lua/minimal/pack/specs/opt/janet.lua
config/nvim/lua/minimal/pack/specs/opt/lsp-commands.lua
config/nvim/lua/minimal/pack/specs/opt/luasnip.lua
config/nvim/lua/minimal/pack/specs/opt/markdown-preview.lua
config/nvim/lua/minimal/pack/specs/opt/molten-nvim.lua
config/nvim/lua/minimal/pack/specs/opt/nvim-colorizer.lua
config/nvim/lua/minimal/pack/specs/opt/nvim-dap.lua
config/nvim/lua/minimal/pack/specs/opt/nvim-dap-ui.lua
config/nvim/lua/minimal/pack/specs/opt/nvim-metals.lua
config/nvim/lua/minimal/pack/specs/opt/nvim-surround.lua
config/nvim/lua/minimal/pack/specs/opt/nvim-treesitter-endwise.lua
config/nvim/lua/minimal/pack/specs/opt/nvim-treesitter-incremental-selection.lua
config/nvim/lua/minimal/pack/specs/opt/nvim-treesitter.lua
config/nvim/lua/minimal/pack/specs/opt/nvim-treesitter-textobjects.lua
config/nvim/lua/minimal/pack/specs/opt/nvim-web-devicons.lua
config/nvim/lua/minimal/pack/specs/opt/one-small-step-for-vimkind.lua
config/nvim/lua/minimal/pack/specs/opt/otter.lua
config/nvim/lua/minimal/pack/specs/opt/plenary.lua
config/nvim/lua/minimal/pack/specs/opt/quicker.lua
config/nvim/lua/minimal/pack/specs/opt/readline.lua
config/nvim/lua/minimal/pack/specs/opt/session.lua
config/nvim/lua/minimal/pack/specs/opt/tabout.lua
config/nvim/lua/minimal/pack/specs/opt/tmux.lua
config/nvim/lua/minimal/pack/specs/opt/trans.lua
config/nvim/lua/minimal/pack/specs/opt/treesj.lua
config/nvim/lua/minimal/pack/specs/opt/ts-autotag.lua
config/nvim/lua/minimal/pack/specs/opt/ultimate-autopair.lua
config/nvim/lua/minimal/pack/specs/opt/vim-conjoin.lua
config/nvim/lua/minimal/pack/specs/opt/vim-dispatch.lua
config/nvim/lua/minimal/pack/specs/opt/vim-easy-align.lua
config/nvim/lua/minimal/pack/specs/opt/vim-fugitive.lua
config/nvim/lua/minimal/pack/specs/opt/vim-projectionist.lua
config/nvim/lua/minimal/pack/specs/opt/vim-sleuth.lua
config/nvim/lua/minimal/pack/specs/opt/vim-table-mode.lua
config/nvim/lua/minimal/pack/specs/opt/vim-test.lua
config/nvim/lua/minimal/pack/specs/opt/vimtex.lua
config/nvim/lua/minimal/pack/specs/opt/which-key.lua
config/nvim/lua/minimal/pack/specs/opt/z.lua
config/nvim/lua/minimal/pack/specs/start/colorcolumn.lua
config/nvim/lua/minimal/pack/specs/start/image.lua
config/nvim/lua/minimal/pack/specs/start/intro.lua
config/nvim/lua/minimal/pack/specs/start/jupytext.lua
config/nvim/lua/minimal/pack/specs/start/multicursor.lua
config/nvim/lua/minimal/pack/specs/start/oil.lua
config/nvim/lua/minimal/pack/specs/start/statuscolumn.lua
config/nvim/lua/minimal/pack/specs/start/statusline.lua
config/nvim/lua/minimal/pack/specs/start/tabline.lua
config/nvim/lua/minimal/pack/specs/start/term.lua
config/nvim/lua/minimal/pack/specs/start/transparent.lua
config/nvim/lua/minimal/pack/specs/start/vscode.lua
config/nvim/lua/minimal/pack/specs/start/winbar.lua
===
41
===
config/nvim/colors:
default.lua

config/nvim/lua/minimal/plugin:
addasync.lua
colorcolumn.lua
expandtab.lua
im
intro.lua
jupytext.lua
lsp-commands.lua
multicursor.lua
readline.lua
session.lua
statuscolumn.lua
statusline.lua
tabline.lua
tabout.lua
term.lua
tmux.lua
trans.lua
vscode.lua
winbar
z.lua


---

## Assistant

_Thinking:_

Let's inspect vim.pack implementation to understand offline/local plugins and lockfile. Maybe installed nvim runtime has lua/vim/pack.lua?

**Tool: shell**

**Input:**
```json
{
  "command": "ls /usr/share/nvim/runtime/lua/vim/pack*; find /usr/share/nvim/runtime/lua/vim -maxdepth 2 -iname '*pack*'; grep -rn \"function vim.pack\\|_plugin_lock_path\\|function M.add\\|local function add\" /usr/share/nvim/runtime/lua/vim/pack* /usr/share/nvim/runtime/lua/vim/shared.lua 2>/dev/null | head -80"
}
```

/usr/share/nvim/runtime/lua/vim/pack.lua

/usr/share/nvim/runtime/lua/vim/pack:
health.lua
_lsp.lua
/usr/share/nvim/runtime/lua/vim/_meta/mpack.lua
/usr/share/nvim/runtime/lua/vim/pack
/usr/share/nvim/runtime/lua/vim/_init_packages.lua
/usr/share/nvim/runtime/lua/vim/pack.lua
/usr/share/nvim/runtime/lua/vim/pack/health.lua:7:  return vim.pack._plugin_lock_path or vim.go.packlockfile
/usr/share/nvim/runtime/lua/vim/pack.lua:1029:  vim.fn.mkdir(vim.fs.dirname(M._plugin_lock_path), 'p')
/usr/share/nvim/runtime/lua/vim/pack.lua:1030:  local fd = assert(uv.fs_open(M._plugin_lock_path, 'w', 438))
/usr/share/nvim/runtime/lua/vim/pack.lua:1157:  M._plugin_lock_path = vim.go.packlockfile
/usr/share/nvim/runtime/lua/vim/pack.lua:1158:  local fd = uv.fs_open(M._plugin_lock_path, 'r', 438)
/usr/share/nvim/runtime/lua/vim/pack.lua:1204:function M.add(specs, opts)
/usr/share/nvim/runtime/lua/vim/pack.lua:1655:local function add_p_data_info(p_data_list, offline)


**Tool: shell**

**Input:**
```json
{
  "command": "nvim --headless +'lua print(debug.getinfo(vim.pack.add,\"S\").source)' +qa 2>&1; nvim --headless +'lua local f=io.open(debug.getinfo(vim.pack.add,\"S\").source:sub(2)); print(f:read(\"*a\"))' +qa 2>&1 | head -200"
}
```

@/usr/share/nvim/runtime/lua/vim/pack.lua
--- @brief
---
--- Install, update, and delete external plugins.
---
---Manages plugins only in a dedicated [vim.pack-directory]() (see |packages|):
---`site/pack/core/opt` subdirectory of "data" |standard-path|. Subdirectory `site` of "data"
---standard path needs to be part of 'packpath'. It usually is, but might not be
---in cases like |--clean| or setting |$XDG_DATA_HOME| during startup.
---Plugin's subdirectory name matches plugin's name in specification.
---It is assumed that all plugins in the directory are managed exclusively by `vim.pack`.
---
---Uses Git to manage plugins and requires present `git` executable.
---Target plugins should be Git repositories with versions as named tags
---following semver convention `v<major>.<minor>.<patch>` (with or without `v` prefix).
---Like `v1.2.0` or `1.2.0`, but not `1.2` or `v1`.
---
---The latest state of all managed plugins is stored inside a [vim.pack-lockfile]()
---located at |'packlockfile'|.
---It is a JSON file that is used to persistently track data about plugins.
---For a more robust config treat lockfile like its part: put under version control, etc.
---In this case all plugins from the lockfile will be installed at once (in alphabetical order) and
---at lockfile's revision (instead of inferring from `version`). This is done on the very first
---`vim.pack` function call to ensure that lockfile is aligned with what is actually on the disk.
---Lockfile should not be edited by hand. Corrupted data for installed plugins is repaired
---(including after deleting whole file), but `version` fields will be missing
---for not yet added plugins.
---
---[vim.pack-examples]()
---
---Basic install and management ~
---
---- Add |vim.pack.add()| call(s) to 'init.lua':
---```lua
---
---vim.pack.add({
---   -- Install "plugin1" and use default branch (usually `main` or `master`)
---   'https://github.com/user/plugin1',
---
---   -- Same as above, but using a table (allows setting other options)
---   { src = 'https://github.com/user/plugin1' },
---
---   -- Specify plugin's name (here the plugin will be called "plugin2"
---   -- instead of "generic-name")
---   { src = 'https://github.com/user/generic-name', name = 'plugin2' },
---
---   -- Specify version to follow during install and update
---   {
---     src = 'https://github.com/user/plugin3',
---     -- Version constraint, see |vim.version.range()|
---     version = vim.version.range('1.0'),
---   },
---   {
---     src = 'https://github.com/user/plugin4',
---     -- Git branch, tag, or commit hash
---     version = 'main',
---   },
---})
---
----- Plugin's code can be used directly after `add()`
---plugin1 = require('plugin1')
---```
---
---- Restart Nvim (for example, with |:restart|). Plugins that were not yet
---installed will be available on disk after `add()` call. Their revision is
---taken from |vim.pack-lockfile| (if present) or inferred from the `version`.
---
---- To update all plugins with new changes:
---    - Execute |:packupdate|. This will download updates from source and
---      show confirmation buffer in a separate tabpage.
---    - Review changes. To confirm all updates execute |:write|.
---      To discard updates execute |:quit|.
---    - (Optionally) |:restart| to start using code from updated plugins.
---
---Use shorter source ~
---
--- Create custom Lua helpers:
---
---```lua
---
---local gh = function(x) return 'https://github.com/' .. x end
---local cb = function(x) return 'https://codeberg.org/' .. x end
---vim.pack.add({ gh('user/plugin1'), cb('user/plugin2') })
---```
---
---Another approach is to utilize Git's `insteadOf` configuration:
---- `git config --global url."https://github.com/".insteadOf "gh:"`
---- `git config --global url."https://codeberg.org/".insteadOf "cb:"`
---- In 'init.lua': `vim.pack.add({ 'gh:user/plugin1', 'cb:user/plugin2' })`.
---  These sources will be used verbatim in |vim.pack-lockfile|, so reusing
---  the config on different machine will require the same Git configuration.
---
---Explore installed plugins ~
---
---- `:packupdate ++offline`
---- Navigate between plugins with `[[` and `]]`. List them with `gO`
---  (|vim.lsp.buf.document_symbol()|).
---
---Switch plugin's version and/or source ~
---
---- Update 'init.lua' for plugin to have desired `version` and/or `src`.
---  Let's say, the switch is for plugin named 'plugin1'.
---- |:restart|. The plugin's state on disk (revision and/or tracked source)
---  is not yet changed. Only plugin's `version` in |vim.pack-lockfile| is updated.
---- Execute `:packupdate plugin1`. The plugin's source is updated. If only
---  switching version, also pass the `++offline` argument.
---- Review changes and either confirm or discard them. If discarded, revert
---  `version` change in 'init.lua' as well or you will be prompted again next time
---  you run `:packupdate`.
---
---Freeze plugin from being updated ~
---
---- Update 'init.lua' for plugin to have `version` set to current revision.
---Get it from |vim.pack-lockfile| (plugin's field `rev`; looks like `abc12345`).
---- |:restart|.
---
---Unfreeze plugin to start receiving updates ~
---
---- Update 'init.lua' for plugin to have `version` set to whichever version
---you want it to be updated.
---- |:restart|.
---
---Revert plugin after an update ~
---
---- Revert the |vim.pack-lockfile| to the state before the update:
---    - If Git tracked: `git checkout HEAD -- nvim-pack-lock.json`
---    - If not tracked: examine log file ("nvim-pack.log" at "log" |standard-path|),
---      locate the revisions before the latest update, and (carefully) adjust
---      current lockfile to have those revisions.
---- |:restart|.
---- `:packupdate ++offline ++lockfile plugin`.
---  Read and confirm.
---
---Synchronize config across machines ~
---
---- On main machine:
---     - Add |vim.pack-lockfile| to VCS.
---     - Push to the remote server.
---- On secondary machine:
---     - Pull from the server.
---     - |:restart|. New plugins (not present locally, but present in the lockfile)
---       are installed at proper revision. If some installation has failed but
---       you know it should not (like due to bad Internet connection),
---       revert |vim.pack-lockfile| and |:restart| again.
---     - `:packupdate ++lockfile`. Read and confirm.
---     - Manually delete outdated plugins (present locally, but were not present
---       in the lockfile prior to restart) with `:packdel plugin`.
---       They can be located by examining the VCS difference of the lockfile
---       (`git diff -- nvim-pack-lock.json` for Git).
---
---Remove plugins from disk ~
---
---- Remove plugin specs from |vim.pack.add()| calls in 'init.lua' or they will be
---  reinstalled later.
---- |:restart|.
---- Use |:packdel| with plugin names to remove. Use `:packdel ++all` to delete
---  all inactive plugins.
---
---Check for pending updates ~
---
---- Run `vim.pack.get(nil, { offline = false })` and check the output for items
---  with different `rev` and `rev_to` fields. To not download new updates
---  from source, use plain `vim.pack.get()`.
---
---Check for issues ~
---
---- Run `:checkhealth vim.pack` and follow recommendations in case of detected issues.
---
--- <pre>help
--- Commands                                             *vim.pack-commands* *E5807*
---
---                                                      *:packu* *:packupdate* *E5808*
--- :packu[pdate][!] [++offline] [++lockfile] [name]
---
---     Interactively update the specified plugins. Skips confirmation when `!` is
---     given. If no plugin names are provided, update all plugins.
---
---     When `++offline` is given, skip downloading new updates.
---
---     When `++lockfile` is given, use revisions from the lockfile.
---
---                                         *:packd* *:packdel* *E5809* *E5810* *E5811*
--- :packd[el][!] {name}
---
---     Remove the specified plugins. Can only remove inactive plugins unless `!`
---     is given.
---
--- :packd[el][!] ++all
---
---     Remove all inactive plugins. When `!` is given, instead remove all plugins.
--- </pre>
---
---[vim.pack-events]()
---
---Performing actions via `vim.pack` functions can trigger these events:
---- [PackChangedPre]() - before trying to change plugin's state.
---- [PackChanged]() - after plugin's state has changed.
---
---Events are triggered in bulk respecting order of plugins in which they are supplied.
---First all `PackChangedPre`, then perform all actions, and only after - all
---`PackChanged` for successful actions. This provides more control for connected


---

## Assistant

_Thinking:_

Need see M.add behavior if plugin dirs pre-populated.

**Tool: shell**

**Input:**
```json
{
  "command": "sed -n '1180,1340p' /usr/share/nvim/runtime/lua/vim/pack.lua; echo ===; grep -n \"offline\\|is_git\\|\\.git\\|rev-parse\\|PackChanged\" /usr/share/nvim/runtime/lua/vim/pack.lua | head -100"
}
```

--- Add plugin to current session
---
--- - For each specification check that plugin exists on disk in |vim.pack-directory|:
---     - If exists, check if its `src` is the same as input. If not - delete
---       immediately to clean install from the new source. Otherwise do nothing.
---     - If doesn't exist, install it by downloading from `src` into `name`
---       subdirectory (via partial blobless `git clone`) and update revision
---       to match `version` (via `git checkout`). Plugin will not be on disk if
---       any step resulted in an error.
--- - For each plugin execute |:packadd| (or customizable `load` function) making
---   it reachable by Nvim.
---
--- Notes:
--- - Installation is done in parallel, but waits for all to finish before
---   continuing next code execution.
--- - If plugin is already present on disk, there are no checks about its current revision.
---   The specified `version` can be not the one actually present on disk.
---   Execute |vim.pack.update()| to synchronize.
--- - Adding plugin second and more times during single session does nothing:
---   only the data from the first adding is registered.
---
--- @param specs (string|vim.pack.Spec)[] List of plugin specifications. String item
--- is treated as `src`.
--- @param opts? vim.pack.keyset.add
function M.add(specs, opts)
  vim.validate('specs', specs, vim.islist, false, 'list')
  opts = vim.tbl_extend('force', { load = vim.v.vim_did_init == 1, confirm = true }, opts or {})
  vim.validate('opts', opts, 'table')

  lock_read(opts.confirm, specs)

  local plug_dir = get_plug_dir()
  local plugs = {} --- @type vim.pack.Plug[]
  for i = 1, #specs do
    plugs[i] = new_plug(specs[i], plug_dir)
  end
  plugs = normalize_plugs(plugs)

  -- Pre-process
  local plugs_to_install = {} --- @type vim.pack.Plug[]
  local needs_lock_write = false
  for _, p in ipairs(plugs) do
    -- Detect `version` change
    local p_lock = plugin_lock.plugins[p.spec.name] or {}
    needs_lock_write = needs_lock_write or p_lock.version ~= p.spec.version
    p_lock.version = p.spec.version
    plugin_lock.plugins[p.spec.name] = p_lock

    -- Register for install
    if not p.info.installed then
      plugs_to_install[#plugs_to_install + 1] = p
      needs_lock_write = true
    end
  end

  -- Install
  if #plugs_to_install > 0 then
    git_ensure_exec()
    install_list(plugs_to_install, opts.confirm)
  end

  if needs_lock_write then
    lock_write()
  end

  -- Register and load those actually on disk while collecting errors
  -- Delay showing all errors to have "good" plugins added first
  local errors = {} --- @type string[]
  for _, p in ipairs(plugs) do
    if p.info.installed then
      local ok, err = pcall(pack_add, p, opts.load) --[[@as string]]
      if not ok then
        p.info.err = err
      end
    end
    if p.info.err ~= '' then
      errors[#errors + 1] = ('`%s`:\n%s'):format(p.spec.name, p.info.err)
    end
  end

  if #errors > 0 then
    local error_str = table.concat(errors, '\n\n')
    error(('vim.pack:\n\n%s'):format(error_str))
  end
end

--- @param p vim.pack.Plug
--- @return string
local function compute_feedback_lines_single(p)
  local active_suffix = active_plugins[p.path] ~= nil and '' or ' (not active)'
  if p.info.err ~= '' then
    return ('## %s%s\n\n %s'):format(p.spec.name, active_suffix, p.info.err:gsub('\n', '\n  '))
  end

  local parts = { ('## %s%s\n'):format(p.spec.name, active_suffix) }
  local version_suffix = p.info.version_str == '' and '' or (' (%s)'):format(p.info.version_str)

  if p.info.sha_head == p.info.sha_target then
    parts[#parts + 1] = table.concat({
      'Path:     ' .. p.path,
      'Source:   ' .. p.spec.src,
      'Revision: ' .. p.info.sha_target .. version_suffix,
    }, '\n')

    local update_details = assert(p.info.update_details)
    if update_details ~= '' then
      local details = update_details:gsub('\n', '\n• ')
      parts[#parts + 1] = '\n\nAvailable newer versions:\n• ' .. details
    end
  else
    parts[#parts + 1] = table.concat({
      'Path:            ' .. p.path,
      'Source:          ' .. p.spec.src,
      'Revision before: ' .. p.info.sha_head,
      'Revision after:  ' .. p.info.sha_target .. version_suffix,
      '',
      'Pending updates:',
      p.info.update_details,
    }, '\n')
  end

  return table.concat(parts, '')
end

--- @param plug_list vim.pack.Plug[]
--- @param skip_same_sha boolean
--- @return string[]
local function compute_feedback_lines(plug_list, skip_same_sha)
  -- Construct plugin line groups for better report
  local report_err, report_update, report_same = {}, {}, {}
  for _, p in ipairs(plug_list) do
    --- @type string[]
    local group_arr = p.info.err ~= '' and report_err
      or (p.info.sha_head ~= p.info.sha_target and report_update or report_same)
    group_arr[#group_arr + 1] = compute_feedback_lines_single(p)
  end

  local lines = {}
  --- @param header string
  --- @param arr string[]
  local function append_report(header, arr)
    if #arr == 0 then
      return
    end
    header = header .. ' ' .. string.rep('─', 79 - header:len())
    table.insert(lines, header)
    vim.list_extend(lines, arr)
  end
  append_report('# Error', report_err)
  append_report('# Update', report_update)
  if not skip_same_sha then
    append_report('# Same', report_same)
  end

  return vim.split(table.concat(lines, '\n\n'), '\n')
end

--- @param plug_list vim.pack.Plug[]
local function feedback_log(plug_list)
  local lines = { ('========== Update %s =========='):format(get_timestamp()) }
  vim.list_extend(lines, compute_feedback_lines(plug_list, true))
===
94:---- `:packupdate ++offline`
105:---  switching version, also pass the `++offline` argument.
130:---- `:packupdate ++offline ++lockfile plugin`.
160:---- Run `vim.pack.get(nil, { offline = false })` and check the output for items
172:--- :packu[pdate][!] [++offline] [++lockfile] [name]
177:---     When `++offline` is given, skip downloading new updates.
195:---- [PackChangedPre]() - before trying to change plugin's state.
196:---- [PackChanged]() - after plugin's state has changed.
199:---First all `PackChangedPre`, then perform all actions, and only after - all
200:---`PackChanged` for successful actions. This provides more control for connected
236:---vim.api.nvim_create_autocmd('PackChanged', { callback = hooks })
377:  -- Using `rev-list -1` shows a commit of reference, while `rev-parse` shows
394:  local res = git_cmd({ 'rev-parse', '--abbrev-ref', 'origin/HEAD' }, cwd)
480:  local name = spec.name or spec.src:gsub('%.git$', '')
651:  PackChangedPre = { update = 'preupdate', delete = 'preuninstall' },
652:  PackChanged = { install = 'install', update = 'update' },
656:--- @param event_name 'PackChangedPre'|'PackChanged'
919:    trigger_events(plug_list, 'PackChangedPre', 'install')
924:    trigger_events(installed, 'PackChanged', 'install')
1420:  trigger_events(plug_list, 'PackChangedPre', 'update')
1434:  trigger_events(updated, 'PackChanged', 'update')
1442:--- @field offline? boolean Whether to skip downloading new updates. Default: `false`.
1491:  opts = vim.tbl_extend('force', { force = false, offline = false, target = 'version' }, opts or {})
1518:    if not opts.offline then
1529:  local infer_title = opts.offline and 'Computing updates' or 'Downloading updates'
1593:  trigger_events(plug_list, 'PackChangedPre', 'delete')
1610:  trigger_events(deleted, 'PackChanged', 'delete')
1651:--- @field offline? boolean
1654:--- @param offline? boolean
1655:local function add_p_data_info(p_data_list, offline)
1667:      if not offline then
1685:  opts = vim.tbl_extend('force', { info = true, offline = true }, opts or {})
1734:    add_p_data_info(res, opts.offline)


**Tool: shell**

**Input:**
```json
{
  "command": "sed -n '1340,1560p' /usr/share/nvim/runtime/lua/vim/pack.lua"
}
```

  vim.list_extend(lines, compute_feedback_lines(plug_list, true))
  lines[#lines + 1] = ''

  local log_path = vim.fn.stdpath('log') .. '/nvim-pack.log'
  vim.fn.mkdir(vim.fs.dirname(log_path), 'p')
  vim.fn.writefile(lines, log_path, 'a')
end

--- @param lines string[]
--- @param on_finish fun(bufnr: integer)
local function show_confirm_buf(lines, on_finish)
  -- Show buffer in a separate tabpage
  local bufnr = api.nvim_create_buf(true, true)
  api.nvim_buf_set_name(bufnr, 'nvim-pack://confirm#' .. bufnr)
  api.nvim_buf_set_lines(bufnr, 0, -1, false, lines)
  vim.cmd.sbuffer({ bufnr, mods = { tab = vim.fn.tabpagenr() } })
  local win_id = api.nvim_get_current_win()

  local delete_buffer = vim.schedule_wrap(function()
    pcall(api.nvim_win_close, win_id, true)
    pcall(api.nvim_buf_delete, bufnr, { force = true })
    vim.cmd.redraw()
  end)

  -- Define action on accepting confirm
  local function finish()
    on_finish(bufnr)
    delete_buffer()
  end
  -- - Use `nested` to allow other events (useful for statuslines)
  nvim_on('BufWriteCmd', nil, { buf = bufnr, nested = true }, finish)

  -- Define action to cancel confirm
  --- @type integer
  local cancel_au_id
  --- @param data vim.api.keyset.create_autocmd.callback_args
  local function on_cancel(data)
    if vim._tointeger(data.match) ~= win_id then
      return
    end
    pcall(api.nvim_del_autocmd, cancel_au_id)
    delete_buffer()
  end
  cancel_au_id = nvim_on('WinClosed', nil, { nested = true }, on_cancel)

  -- Set buffer-local options last (so that user autocmmands could override)
  vim.bo[bufnr].modified = false
  vim.bo[bufnr].modifiable = false
  vim.bo[bufnr].buftype = 'acwrite'
  vim.bo[bufnr].filetype = 'nvim-pack'

  -- Attach in-process LSP for more capabilities
  vim.lsp.buf_attach_client(bufnr, require('vim.pack._lsp').client_id)
end

--- Get map of plugin names that need update based on confirmation buffer
--- content: all plugin sections present in "# Update" section.
--- @param bufnr integer
--- @return table<string,boolean>
local function get_update_map(bufnr)
  local lines = api.nvim_buf_get_lines(bufnr, 0, -1, false)
  --- @type table<string,boolean>, boolean
  local res, is_in_update = {}, false
  for _, l in ipairs(lines) do
    local name = l:match('^## (.+)$')
    if name and is_in_update then
      res[name:gsub(' %(not active%)$', '')] = true
    end

    local group = l:match('^# (%S+)')
    if group then
      is_in_update = group == 'Update'
    end
  end
  return res
end

--- Checkout plugins to the update target
--- @param plug_list vim.pack.Plug[]
local function update_list(plug_list)
  trigger_events(plug_list, 'PackChangedPre', 'update')

  local timestamp = get_timestamp()
  --- @async
  --- @param p vim.pack.Plug
  local function do_update(p)
    checkout(p, timestamp)
    p.info.updated = true
  end
  run_list(plug_list, do_update, 'Applying updates')

  local updated = vim.tbl_filter(function(p)
    return p.info.updated == true
  end, plug_list)
  trigger_events(updated, 'PackChanged', 'update')
end

--- @class vim.pack.keyset.update
--- @inlinedoc
--- @field package _ex? boolean
--- @field force? boolean Whether to skip confirmation and make updates immediately. Default `false`.
---
--- @field offline? boolean Whether to skip downloading new updates. Default: `false`.
---
--- How to compute a new plugin revision. One of:
---   - "version" (default): use latest revision matching `version` from plugin specification.
---   - "lockfile": use revision from the lockfile. For reverting or performing controlled update.
--- @field target? string

--- Update plugins
---
--- - Download new changes from source.
--- - Infer update info (current/target revisions, changelog, etc.).
--- - If `force` is `false` (default), show confirmation buffer.
---   If `force` is `true`, make updates right away.
---
--- Notes:
--- - Every actual update is logged in "nvim-pack.log" file inside "log" |standard-path|.
--- - It doesn't update source's default branch if it has changed (like from `master` to `main`).
---   To have `version = nil` point to a new default branch, re-install the plugin
---   (|vim.pack.del()| + |vim.pack.add()|).
---
--- Confirmation buffer ~
---
--- The goal of the confirmation buffer is to show update details for the user to read, confirm
--- (execute |:write|) or deny (execute |:quit|) the update.
---
--- Pending changes starting with `>` will be applied while the ones starting with `<` will be
--- reverted.
---
--- There are convenience buffer-local mappings:
--- - |]]| and |[[| to navigate through plugin sections.
---
--- Some features are provided via LSP:
--- - 'textDocument/documentLink' - compute links for plugin paths, sources,
---   commits, and tags. Makes a best effort educated guess about a link structure.
---   Use |gx| to open a link to an object at cursor.
--- - 'textDocument/documentSymbol' (`gO` via |lsp-defaults| or |vim.lsp.buf.document_symbol()|) -
---   show structure of the buffer.
--- - 'textDocument/hover' (`K` via |lsp-defaults| or |vim.lsp.buf.hover()|) - show more
---   information at cursor. Like details of particular pending change or newer tag.
--- - 'textDocument/codeAction' (`gra` via |lsp-defaults| or |vim.lsp.buf.code_action()|) - show
---   code actions relevant for "plugin at cursor". Like "delete" (after extra confirmation for
---   active plugins), "update" or "skip updating" (if there are pending updates).
---
--- @param names? string[] List of plugin names to update. Must be managed
--- by |vim.pack|, not necessarily already added to current session.
--- Default: names of all plugins managed by |vim.pack|.
--- @param opts? vim.pack.keyset.update
function M.update(names, opts)
  vim.validate('names', names, vim.islist, true, 'list')
  opts = vim.tbl_extend('force', { force = false, offline = false, target = 'version' }, opts or {})

  local plug_list = plug_list_from_names(names)
  if #plug_list == 0 then
    if opts._ex then
      util.echo_err(N_('E5808: Nothing to update'))
    end
    return
  end
  git_ensure_exec()
  lock_read()

  -- Infer update details
  local needs_lock_write = opts.force or false

  --- @async
  --- @param p vim.pack.Plug
  local function infer_details(p)
    local l_data = plugin_lock.plugins[p.spec.name]
    -- Ensure proper `origin` if needed
    if l_data.src ~= p.spec.src then
      git_cmd({ 'remote', 'set-url', 'origin', p.spec.src }, p.path)
      plugin_lock.plugins[p.spec.name].src = p.spec.src
      needs_lock_write = true
    end

    -- Fetch
    if not opts.offline then
      git_fetch(p.path)
    end

    -- Compute change info: changelog if any, new tags if nothing to update
    if opts.target == 'lockfile' then
      p.info.version_str = '*lockfile*'
      p.info.sha_target = l_data.rev
    end
    infer_update_details(p)
  end
  local infer_title = opts.offline and 'Computing updates' or 'Downloading updates'
  run_list(plug_list, infer_details, infer_title)

  -- Update and show report
  if opts.force then
    local plugs_to_update = vim.tbl_filter(function(p)
      return p.info.sha_head ~= p.info.sha_target
    end, plug_list)
    update_list(plugs_to_update)
  end

  if needs_lock_write then
    lock_write()
  end

  if opts.force then
    feedback_log(plug_list)
    return
  end

  -- Show report in new buffer in separate tabpage
  local lines = compute_feedback_lines(plug_list, false)
  show_confirm_buf(lines, function(bufnr)
    local to_update = get_update_map(bufnr)
    if not next(to_update) then
      notify('Nothing to update', 'WARN')
      return
    end

    --- @param p vim.pack.Plug
    local plugs_to_update = vim.tbl_filter(function(p)
      return to_update[p.spec.name]


---

## Assistant

_Thinking:_

Key: vim.pack only installs if not installed. It treats plugin as installed if path exists? Need see new_plug / info. If pre-populated dir with .git repo at correct rev, it'll accept. If not .git maybe info.installed stat? Let's inspect.

**Tool: shell**

**Input:**
```json
{
  "command": "grep -n \"local function new_plug\\|installed =\\|function.*info\\|sha_head\\|local function get_plug_dir\\|lock_read\" /usr/share/nvim/runtime/lua/vim/pack.lua | head -100; sed -n '300,540p' /usr/share/nvim/runtime/lua/vim/pack.lua"
}
```

310:local function get_plug_dir()
495:--- @field sha_head? string Git hash of HEAD.
508:local function new_plug(spec, plug_dir)
511:  local info = { err = '', installed = plugin_lock.plugins[spec_resolved.name] ~= nil }
852:  p.info.sha_head = p.info.sha_head or git_get_hash('HEAD', p.path)
914:    p.info.installed = true
921:    local installed = vim.tbl_filter(function(p)
922:      return p.info.installed == true
941:  local sha_head = assert(p.info.sha_head)
945:  if sha_head ~= sha_target then
946:    local range = sha_head .. '...' .. sha_target
967:    older_tags = git_cmd({ 'tag', '--list', '--no-contains', sha_head }, p.path)
969:  local cur_tags = git_cmd({ 'tag', '--list', '--points-at', sha_head }, p.path)
1074:  local installed = {} --- @type table<string,string>
1152:local function lock_read(confirm, specs)
1209:  lock_read(opts.confirm, specs)
1277:  if p.info.sha_head == p.info.sha_target then
1293:      'Revision before: ' .. p.info.sha_head,
1313:      or (p.info.sha_head ~= p.info.sha_target and report_update or report_same)
1501:  lock_read()
1535:      return p.info.sha_head ~= p.info.sha_target
1591:  lock_read()
1655:local function add_p_data_info(p_data_list, offline)
1672:      p_data.rev = plug.info.sha_head
1694:  lock_read()
--- @field version? string|vim.VersionRange Plugin `version`, as supplied in `spec`.

--- @nodoc
--- @class vim.pack.Lock
--- @field plugins table<string, vim.pack.LockData> Map from plugin name to its lock data.

--- @type vim.pack.Lock
local plugin_lock

--- @return string
local function get_plug_dir()
  return vim.fs.joinpath(vim.fn.stdpath('data'), 'site', 'pack', 'core', 'opt')
end

-- Git ------------------------------------------------------------------------

--- @async
--- @param cmd string[]
--- @param cwd? string
--- @return string
local function git_cmd(cmd, cwd)
  -- Use '-c gc.auto=0' to disable `stderr` "Auto packing..." messages
  cmd = vim.list_extend({ 'git', '-c', 'gc.auto=0' }, cmd)
  local env = vim.fn.environ() --- @type table<string,string>
  env.GIT_DIR, env.GIT_WORK_TREE, env.GIT_INDEX_FILE = nil, nil, nil
  local sys_opts = { cwd = cwd, text = true, env = env, clear_env = true }
  local out = async.await(3, vim.system, cmd, sys_opts) --- @type vim.SystemCompleted
  async.await(1, vim.schedule)
  local stderr = out.stderr or ''
  if out.code ~= 0 then
    error(stderr)
  end
  if stderr ~= '' then
    vim.schedule(function()
      vim.notify(stderr:gsub('\n+$', ''), vim.log.levels.WARN)
    end)
  end
  return (assert(out.stdout):gsub('\n+$', ''))
end

--- @param x string
local function parse_semver(x)
  return vim.version.parse(x, { strict = true })
end

--- @type vim.Version
local git_version

local function git_ensure_exec()
  local ok, sys = pcall(vim.system, { 'git', 'version' })
  if not ok then
    error('No `git` executable')
  end
  git_version = vim.version.parse(assert(sys:wait().stdout)) --[[@as vim.Version]]
end

--- @async
--- @param url string
--- @param path string
local function git_clone(url, path)
  local cmd = { 'clone', '--quiet', '--no-checkout' }

  if vim.startswith(url, 'file://') then
    cmd[#cmd + 1] = '--no-hardlinks'
  elseif git_version >= parse_semver('2.27.0') then
    cmd[#cmd + 1] = '--filter=blob:none'
  end

  vim.list_extend(cmd, { '--origin', 'origin', url, path })
  git_cmd(cmd, uv.cwd())
end

--- @async
--- @param ref string
--- @param cwd string
--- @return string
local function git_get_hash(ref, cwd)
  -- Using `rev-list -1` shows a commit of reference, while `rev-parse` shows
  -- hash of reference. Those are different for annotated tags.
  return git_cmd({ 'rev-list', '-1', ref }, cwd)
end

--- @async
--- @param cwd string
local function git_fetch(cwd)
  -- Using '--tags --force' means conflicting tags will be synced with remote
  local args = { 'fetch', '--quiet', '--tags', '--force', '--recurse-submodules=yes', 'origin' }
  git_cmd(args, cwd)
end

--- @async
--- @param cwd string
--- @return string
local function git_get_default_branch(cwd)
  local res = git_cmd({ 'rev-parse', '--abbrev-ref', 'origin/HEAD' }, cwd)
  return (res:gsub('^origin/', ''))
end

--- @async
--- @param cwd string
--- @return string[]
local function git_get_branches(cwd)
  local def_branch = git_get_default_branch(cwd)
  local cmd = { 'branch', '--remote', '--list', '--format=%(refname:short)', '--', 'origin/**' }
  local stdout = git_cmd(cmd, cwd)
  local res = {} --- @type string[]
  for l in vim.gsplit(stdout, '\n') do
    local branch = l:match('^origin/(.+)$')
    local pos = branch == def_branch and 1 or (#res + 1)
    table.insert(res, pos, branch)
  end
  return res
end

--- @async
--- @param cwd string
--- @return string[]
local function git_get_tags(cwd)
  local tags = git_cmd({ 'tag', '--list', '--sort=-v:refname' }, cwd)
  return tags == '' and {} or vim.split(tags, '\n')
end

-- Plugin operations ----------------------------------------------------------

--- @param msg string|string[]
--- @param level ('DEBUG'|'TRACE'|'INFO'|'WARN'|'ERROR')?
local function notify(msg, level)
  msg = type(msg) == 'table' and table.concat(msg, '\n') or msg
  vim.notify('vim.pack: ' .. msg, vim.log.levels[level or 'INFO'])
  vim.cmd.redraw()
end

--- @param x string|vim.VersionRange
--- @return boolean
local function is_version(x)
  return type(x) == 'string' or (type(x) == 'table' and pcall(x.has, x, '1'))
end

--- @param x string
--- @return boolean
local function is_semver(x)
  return parse_semver(x) ~= nil
end

--- @param x any
local function is_nonempty_string(x)
  return type(x) == 'string' and x ~= ''
end

--- @return string
local function get_timestamp()
  return vim.fn.strftime('%Y-%m-%d %H:%M:%S')
end

--- @class vim.pack.Spec
---
--- URI from which to install and pull updates. Any format supported by `git clone` is allowed.
--- @field src string
---
--- Name of plugin. Will be used as directory name. Default: `src` repository name.
--- @field name? string
---
--- Version to use for install and updates. Can be:
--- - `nil` (no value, default) to use repository's default branch (usually `main` or `master`).
--- - String to use specific branch, tag, or commit hash.
--- - Output of |vim.version.range()| to install the greatest/last semver tag
---   inside the version constraint.
--- @field version? string|vim.VersionRange
---
--- @field data? any Arbitrary data associated with a plugin.

--- @alias vim.pack.SpecResolved { src: string, name: string, version: nil|string|vim.VersionRange, data: any|nil }

--- @param spec string|vim.pack.Spec
--- @return vim.pack.SpecResolved
local function normalize_spec(spec)
  -- and/or narrowing: EmmyLuaLs/emmylua-analyzer-rust#1260
  spec = (type(spec) == 'string' and { src = spec } or spec) --[[@as vim.pack.Spec]]
  vim.validate('spec', spec, 'table')
  vim.validate('spec.src', spec.src, is_nonempty_string, false, 'non-empty string')
  local name = spec.name or spec.src:gsub('%.git$', '')
  name = (type(name) == 'string' and name or ''):match('[^/]+$') or ''
  vim.validate('spec.name', name, is_nonempty_string, true, 'non-empty string')
  vim.validate('spec.version', spec.version, is_version, true, 'string or vim.VersionRange')
  return { src = spec.src, name = name, version = spec.version, data = spec.data }
end

--- @class (private) vim.pack.PlugInfo
--- @field err string The latest error when working on plugin. If non-empty,
---   all further actions should not be done (including triggering events).
--- @field installed? boolean Whether plugin was successfully installed.
--- @field updated? boolean Whether plugin was successfully updated.
--- @field version_str? string `spec.version` with resolved version range.
--- @field version_ref? string Resolved version as Git reference (if different
---   from `version_str`).
--- @field sha_head? string Git hash of HEAD.
--- @field sha_target? string Git hash of `version_ref`.
--- @field update_details? string Details about the update:: changelog if HEAD
---   and target are different, available newer tags otherwise.

--- @class (private) vim.pack.Plug
--- @field spec vim.pack.SpecResolved
--- @field path string
--- @field info vim.pack.PlugInfo Gathered information about plugin.

--- @param spec string|vim.pack.Spec
--- @param plug_dir string?
--- @return vim.pack.Plug
local function new_plug(spec, plug_dir)
  local spec_resolved = normalize_spec(spec)
  local path = vim.fs.joinpath(plug_dir or get_plug_dir(), spec_resolved.name)
  local info = { err = '', installed = plugin_lock.plugins[spec_resolved.name] ~= nil }
  return { spec = spec_resolved, path = path, info = info }
end

--- Normalize plug array: gather non-conflicting data from duplicated entries.
--- @param plugs vim.pack.Plug[]
--- @return vim.pack.Plug[]
local function normalize_plugs(plugs)
  --- @type table<string, { plug: vim.pack.Plug, id: integer }>
  local plug_map = {}
  local n = 0
  for _, p in ipairs(plugs) do
    -- Collect
    if not plug_map[p.path] then
      n = n + 1
      plug_map[p.path] = { plug = p, id = n }
    end
    local p_data = plug_map[p.path]
    -- TODO(echasnovski): if both versions are `vim.VersionRange`, collect as
    -- their intersection. Needs `vim.version.intersect`.
    p_data.plug.spec.version = vim.nonnil(p_data.plug.spec.version, p.spec.version)

    -- Ensure no conflicts
    local spec_ref = p_data.plug.spec
    local spec = p.spec
    if spec_ref.src ~= spec.src then
      local src_1 = tostring(spec_ref.src)
      local src_2 = tostring(spec.src)
      error(('Conflicting `src` for `%s`:\n%s\n%s'):format(spec.name, src_1, src_2))
    end


**Tool: shell**

**Input:**
```json
{
  "command": "sed -n '900,1060p' /usr/share/nvim/runtime/lua/vim/pack.lua; sed -n '100,300p' /usr/share/nvim/runtime/lua/vim/pack.lua"
}
```

--- @param confirm? boolean
local function install_list(plug_list, confirm)
  local timestamp = get_timestamp()
  --- @async
  --- @param p vim.pack.Plug
  local function do_install(p)
    git_clone(p.spec.src, p.path)

    plugin_lock.plugins[p.spec.name].src = p.spec.src

    -- Prefer revision from the lockfile instead of using `version`
    p.info.sha_target = (plugin_lock.plugins[p.spec.name] or {}).rev

    checkout(p, timestamp, true)
    p.info.installed = true
  end

  -- Install possibly after user confirmation
  if not confirm or confirm_install(plug_list) then
    trigger_events(plug_list, 'PackChangedPre', 'install')
    run_list(plug_list, do_install, 'Installing plugins')
    local installed = vim.tbl_filter(function(p)
      return p.info.installed == true
    end, plug_list)
    trigger_events(installed, 'PackChanged', 'install')
  end

  -- Ensure that not fully installed plugins are absent on disk and in lockfile
  for _, p in ipairs(plug_list) do
    if not (p.info.installed and uv.fs_stat(p.path) ~= nil) then
      plugin_lock.plugins[p.spec.name] = nil
      vim.fs.rm(p.path, { recursive = true, force = true })
    end
  end
end

--- @async
--- @param p vim.pack.Plug
local function infer_update_details(p)
  p.info.update_details = ''
  infer_revisions(p)
  local sha_head = assert(p.info.sha_head)
  local sha_target = assert(p.info.sha_target)

  -- Try showing log of changes (if any)
  if sha_head ~= sha_target then
    local range = sha_head .. '...' .. sha_target
    local format = '--pretty=format:%m %h │ %s%d'
    -- Show only tags near commits (not `origin/main`, etc.)
    local decorate = '--decorate-refs=refs/tags'
    -- `--topo-order` makes showing divergent branches nicer, but by itself
    -- doesn't ensure that reverted ("left", shown with `<`) and added
    -- ("right", shown with `>`) commits have fixed order.
    local l = git_cmd({ 'log', format, '--topo-order', '--left-only', decorate, range }, p.path)
    local r = git_cmd({ 'log', format, '--topo-order', '--right-only', decorate, range }, p.path)
    p.info.update_details = l == '' and r or (r == '' and l or (l .. '\n' .. r))
    return
  end

  -- Suggest newer semver tags (i.e. greater than greatest past semver tag)
  local all_semver_tags = vim.tbl_filter(is_semver, git_get_tags(p.path))
  if #all_semver_tags == 0 then
    return
  end

  local older_tags = ''
  if git_version >= parse_semver('2.13.0') then
    older_tags = git_cmd({ 'tag', '--list', '--no-contains', sha_head }, p.path)
  end
  local cur_tags = git_cmd({ 'tag', '--list', '--points-at', sha_head }, p.path)
  local past_tags = vim.split(older_tags, '\n')
  vim.list_extend(past_tags, vim.split(cur_tags, '\n'))

  local any_version = vim.version.range('*') --[[@as vim.VersionRange]]
  local last_version = get_last_semver_tag(past_tags, any_version)

  local newer_semver_tags = vim.tbl_filter(function(x)
    return vim.version.gt(x, last_version)
  end, all_semver_tags)

  table.sort(newer_semver_tags, vim.version.gt)
  p.info.update_details = table.concat(newer_semver_tags, '\n')
end

--- @param plug vim.pack.Plug
--- @param load? boolean|fun(plug_data: {spec: vim.pack.Spec, path: string})
local function pack_add(plug, load)
  -- Add plugin only once, i.e. no overriding of spec. This allows users to put
  -- plugin first to fully control its spec.
  if active_plugins[plug.path] then
    return
  end

  n_active_plugins = n_active_plugins + 1
  active_plugins[plug.path] = { plug = plug, id = n_active_plugins }

  if vim.is_callable(load) then
    ---@cast load -boolean, -nil
    load({ spec = vim.deepcopy(plug.spec), path = plug.path })
    return
  end

  -- NOTE: The `:packadd` specifically seems to not handle spaces in dir name
  vim.cmd.packadd({ vim.fn.escape(plug.spec.name, ' '), bang = not load, magic = { file = false } })

  -- The `:packadd` only sources plain 'plugin/' files. Execute 'after/' scripts
  -- if not during startup (when they will be sourced later, even if
  -- `vim.pack.add` is inside user's 'plugin/')
  -- See https://github.com/vim/vim/issues/15584
  -- Deliberately do so after executing all currently known 'plugin/' files.
  if vim.v.vim_did_enter == 1 and load then
    local after_paths = vim.fn.glob(plug.path .. '/after/plugin/**/*.{vim,lua}', false, true)
    --- @param path string
    vim.tbl_map(function(path)
      vim.cmd.source({ path, magic = { file = false } })
    end, after_paths)
  end
end

local function lock_write()
  -- Serialize `version`
  local lock = vim.deepcopy(plugin_lock)
  for _, l_data in pairs(lock.plugins) do
    local version = l_data.version
    if version then
      l_data.version = type(version) == 'string' and ("'%s'"):format(version) or tostring(version)
    end
  end

  vim.fn.mkdir(vim.fs.dirname(M._plugin_lock_path), 'p')
  local fd = assert(uv.fs_open(M._plugin_lock_path, 'w', 438))

  local data = vim.json.encode(lock, { indent = '  ', sort_keys = true })
  assert(uv.fs_write(fd, data .. '\n'))
  assert(uv.fs_close(fd))
end

--- @param names string[]
--- @param plug_dir string
local function lock_repair(names, plug_dir)
  --- @async
  local function f()
    for _, name in ipairs(names) do
      local path = vim.fs.joinpath(plug_dir, name)
      -- Try reusing existing table to preserve maybe present `version`
      local data = plugin_lock.plugins[name] or {}
      data.rev = git_get_hash('HEAD', path)
      data.src = git_cmd({ 'remote', 'get-url', 'origin' }, path)
      plugin_lock.plugins[name] = data
    end
  end
  async.run(f):wait(max_timeout)
end

--- Sync lockfile data and installed plugins:
--- - Install plugins that have proper lockfile data but are not on disk.
--- - Repair corrupted lock data for installed plugins.
--- - Remove unrepairable corrupted lock data and plugins.
--- @param confirm boolean
--- @param specs (string|vim.pack.Spec)[] Plugin specs provided by the user. Can contain
--- fields outside of what is in the lockfile to be passed down to events.
---- Update 'init.lua' for plugin to have desired `version` and/or `src`.
---  Let's say, the switch is for plugin named 'plugin1'.
---- |:restart|. The plugin's state on disk (revision and/or tracked source)
---  is not yet changed. Only plugin's `version` in |vim.pack-lockfile| is updated.
---- Execute `:packupdate plugin1`. The plugin's source is updated. If only
---  switching version, also pass the `++offline` argument.
---- Review changes and either confirm or discard them. If discarded, revert
---  `version` change in 'init.lua' as well or you will be prompted again next time
---  you run `:packupdate`.
---
---Freeze plugin from being updated ~
---
---- Update 'init.lua' for plugin to have `version` set to current revision.
---Get it from |vim.pack-lockfile| (plugin's field `rev`; looks like `abc12345`).
---- |:restart|.
---
---Unfreeze plugin to start receiving updates ~
---
---- Update 'init.lua' for plugin to have `version` set to whichever version
---you want it to be updated.
---- |:restart|.
---
---Revert plugin after an update ~
---
---- Revert the |vim.pack-lockfile| to the state before the update:
---    - If Git tracked: `git checkout HEAD -- nvim-pack-lock.json`
---    - If not tracked: examine log file ("nvim-pack.log" at "log" |standard-path|),
---      locate the revisions before the latest update, and (carefully) adjust
---      current lockfile to have those revisions.
---- |:restart|.
---- `:packupdate ++offline ++lockfile plugin`.
---  Read and confirm.
---
---Synchronize config across machines ~
---
---- On main machine:
---     - Add |vim.pack-lockfile| to VCS.
---     - Push to the remote server.
---- On secondary machine:
---     - Pull from the server.
---     - |:restart|. New plugins (not present locally, but present in the lockfile)
---       are installed at proper revision. If some installation has failed but
---       you know it should not (like due to bad Internet connection),
---       revert |vim.pack-lockfile| and |:restart| again.
---     - `:packupdate ++lockfile`. Read and confirm.
---     - Manually delete outdated plugins (present locally, but were not present
---       in the lockfile prior to restart) with `:packdel plugin`.
---       They can be located by examining the VCS difference of the lockfile
---       (`git diff -- nvim-pack-lock.json` for Git).
---
---Remove plugins from disk ~
---
---- Remove plugin specs from |vim.pack.add()| calls in 'init.lua' or they will be
---  reinstalled later.
---- |:restart|.
---- Use |:packdel| with plugin names to remove. Use `:packdel ++all` to delete
---  all inactive plugins.
---
---Check for pending updates ~
---
---- Run `vim.pack.get(nil, { offline = false })` and check the output for items
---  with different `rev` and `rev_to` fields. To not download new updates
---  from source, use plain `vim.pack.get()`.
---
---Check for issues ~
---
---- Run `:checkhealth vim.pack` and follow recommendations in case of detected issues.
---
--- <pre>help
--- Commands                                             *vim.pack-commands* *E5807*
---
---                                                      *:packu* *:packupdate* *E5808*
--- :packu[pdate][!] [++offline] [++lockfile] [name]
---
---     Interactively update the specified plugins. Skips confirmation when `!` is
---     given. If no plugin names are provided, update all plugins.
---
---     When `++offline` is given, skip downloading new updates.
---
---     When `++lockfile` is given, use revisions from the lockfile.
---
---                                         *:packd* *:packdel* *E5809* *E5810* *E5811*
--- :packd[el][!] {name}
---
---     Remove the specified plugins. Can only remove inactive plugins unless `!`
---     is given.
---
--- :packd[el][!] ++all
---
---     Remove all inactive plugins. When `!` is given, instead remove all plugins.
--- </pre>
---
---[vim.pack-events]()
---
---Performing actions via `vim.pack` functions can trigger these events:
---- [PackChangedPre]() - before trying to change plugin's state.
---- [PackChanged]() - after plugin's state has changed.
---
---Events are triggered in bulk respecting order of plugins in which they are supplied.
---First all `PackChangedPre`, then perform all actions, and only after - all
---`PackChanged` for successful actions. This provides more control for connected
---plugins, like by specifying dependencies before the plugin itself.
---
---The |event-data| has these keys (type: `vim.event.packchanged.data`):
---- `active` - whether plugin was added via |vim.pack.add()| to current session.
---- `kind` - one of "install" (install on disk; before loading),
---  "update" (update already installed plugin; might be not loaded),
---  "delete" (delete from disk).
---- `spec` - plugin's specification with defaults made explicit.
---- `path` - full path to plugin's directory.
---
--- These events can be used to execute plugin hooks. For example:
---```lua
---local hooks = function(ev)
---   -- Use available |event-data|
---   local name, kind = ev.data.spec.name, ev.data.kind
---
---   -- Run build script after plugin's code has changed
---   if name == 'plug-1' and (kind == 'install' or kind == 'update') then
---     -- Append `:wait()` if you need synchronous execution
---     vim.system({ 'make' }, { cwd = ev.data.path })
---   end
---
---   -- If action relies on code from the plugin (like user command or
---   -- Lua code), make sure to explicitly load it first
---   if name == 'plug-2' and kind == 'update' then
---     if not ev.data.active then
---       vim.cmd.packadd('plug-2')
---     end
---     vim.cmd('PlugTwoUpdate')
---     require('plug2').after_update()
---   end
---end
---
----- If hooks need to run on install, run this before `vim.pack.add()`
----- To act on install from lockfile, run before very first `vim.pack.add()`
---vim.api.nvim_create_autocmd('PackChanged', { callback = hooks })
---```
---[vim.pack-manifest]()
---
---Plugins can come with a special top level `pkg.json` manifest file with extra
---information. If present, `vim.pack` uses it for improved user experience:
---- Apply |:source| for scripts after triggering corresponding |vim.pack-events|.
---  This allows plugins to define hooks that will be executed during plugin's lifetime.
---  Sourcing is done with special context:
---    - The |current-directory| is temporarily set to plugin's root (to make
---      it easier to run |vim.system()| commands).
---    - Plugin's path is temporarily ensured to be inside |'runtimepath'| (so script
---      can use |require()| with plugin's module, possibly with explicit |package.loaded|
---      reset inside `"update"` scripts).
---- Running |:checkhealth| for `vim.pack` will perform extra checks to ensure
---  healthy plugin installation.
---
---Full specification see at https://packspec.org/. See also |vim.pack.Manifest|.
---A simple example:
---```json
---{
---   "name": "best-plugin.nvim",
---   "description": "The best plugin for Neovim",
---   "version": "1.0.0",
---   "engines": {
---     "nvim": ">=0.13.0",
---     "vim": ">=9.1.0"
---   },
---   "scripts": {
---     "install": "scripts/install.lua",
---     "preupdate": "scripts/preupdate.vim",
---     "update": "scripts/update.vim",
---     "preuninstall": "scripts/preuninstall.lua"
---   },
---   "dependencies": [
---     {
---       "src": "https://github.com/user/plugin1"
---     },
---     {
---       "src": "https://github.com/user/plugin2",
---       "version": ">=1.0.0"
---     },
---     {
---       "src": "https://github.com/user/plugin3",
---       "version": "'branch'"
---     }
---   ]
---}
---```

local api = vim.api
local uv = vim.uv
---@diagnostic disable-next-line: no-unknown
local async = require('vim.async')
local util = require('vim._core.util')
local nvim_on = util.nvim_on
local N_ = vim.fn.gettext

local M = {}

--- @nodoc
--- @class vim.pack.LockData
--- @field rev string Latest recorded revision.
--- @field src string Plugin source.
--- @field version? string|vim.VersionRange Plugin `version`, as supplied in `spec`.


---

## Assistant

_Thinking:_

Lockfile read path uses vim.go.packlockfile default `$XDG_CONFIG_HOME/nvim/nvim-pack-lock.json`. Need lockfile in package config tree yes.

If preinstall plugins as full store copies, vim.pack's lock_read checks disk and git info? Let's inspect lock_read.

**Tool: shell**

**Input:**
```json
{
  "command": "sed -n '1060,1205p' /usr/share/nvim/runtime/lua/vim/pack.lua"
}
```

--- fields outside of what is in the lockfile to be passed down to events.
local function lock_sync(confirm, specs)
  if type(plugin_lock.plugins) ~= 'table' then
    plugin_lock.plugins = {}
  end

  -- Compute installed plugins
  local plug_dir = get_plug_dir()
  if uv.fs_stat(plug_dir) == nil then
    vim.fn.mkdir(plug_dir, 'p')
  end

  -- NOTE: The directory traversal is done on every startup, but it is very fast.
  -- Also, single `vim.fs.dir()` scales better than on demand `uv.fs_stat()` checks.
  local installed = {} --- @type table<string,string>
  for name, fs_type in vim.fs.dir(plug_dir) do
    installed[name] = fs_type
    plugin_lock.plugins[name] = plugin_lock.plugins[name] or {}
  end

  -- Traverse once optimizing for "regular startup" (no repair, no install)
  local to_install = {} --- @type vim.pack.Plug[]
  local to_repair = {} --- @type string[]
  local to_remove = {} --- @type string[]
  for name, data in pairs(plugin_lock.plugins) do
    if type(data) ~= 'table' then
      data = {} ---@diagnostic disable-line: missing-fields
      plugin_lock.plugins[name] = data
    end

    -- Deserialize `version`
    local version = data.version
    if type(version) == 'string' then
      data.version = version:match("^'(.+)'$") or vim.version.range(version)
    end

    -- Synchronize
    local is_bad_lock = type(data.rev) ~= 'string' or type(data.src) ~= 'string'
    local is_bad_plugin = installed[name] and installed[name] ~= 'directory'
    if is_bad_lock or is_bad_plugin then
      local t = installed[name] == 'directory' and to_repair or to_remove
      t[#t + 1] = name
    elseif not installed[name] then
      local spec ---@type vim.pack.Spec
      -- Try reusing spec from user's `vim.pack.add()` (matters for events)
      -- Delay until this point when shaving milliseconds shouldn't matter much
      for _, s in ipairs(specs) do
        local ok, s_norm = pcall(normalize_spec, s)
        if ok and s_norm.name == name then
          spec = vim.deepcopy(s_norm)
        end
      end

      -- Force fields relevant to actual installation, try to preserve others
      spec = spec or {}
      spec.src = data.src
      spec.name = name
      spec.version = spec.version or data.version

      to_install[#to_install + 1] = new_plug(spec, plug_dir)
    end
  end

  -- Perform actions if needed
  if #to_install > 0 then
    table.sort(to_install, function(a, b)
      return a.spec.name < b.spec.name
    end)
    git_ensure_exec()
    install_list(to_install, confirm)
  end

  if #to_repair > 0 then
    lock_repair(to_repair, plug_dir)
    table.sort(to_repair)
    notify('Repaired corrupted lock data for plugins: ' .. table.concat(to_repair, ', '), 'WARN')
    lock_write()
  end

  if #to_remove > 0 then
    for _, name in ipairs(to_remove) do
      plugin_lock.plugins[name] = nil
      vim.fs.rm(vim.fs.joinpath(plug_dir, name), { recursive = true, force = true })
    end
    table.sort(to_remove)
    notify('Removed corrupted lock data for plugins: ' .. table.concat(to_remove, ', '), 'WARN')
    lock_write()
  end
end

--- @param confirm? boolean
--- @param specs? (string|vim.pack.Spec)[]
local function lock_read(confirm, specs)
  if plugin_lock then
    return
  end

  M._plugin_lock_path = vim.go.packlockfile
  local fd = uv.fs_open(M._plugin_lock_path, 'r', 438)
  if fd then
    local stat = assert(uv.fs_fstat(fd))
    local data = assert(uv.fs_read(fd, stat.size, 0))
    assert(uv.fs_close(fd))
    plugin_lock = vim.json.decode(data)
  else
    plugin_lock = { plugins = {} }
  end

  lock_sync(confirm ~= false, specs or {})
end

--- @class vim.pack.keyset.add
--- @inlinedoc
--- Load `plugin/` files and `ftdetect/` scripts. If `false`, works like `:packadd!`.
--- If function, called with plugin data and is fully responsible for loading plugin.
--- Default `false` during |init.lua| sourcing and `true` afterwards.
--- @field load? boolean|fun(plug_data: {spec: vim.pack.Spec, path: string})
---
--- @field confirm? boolean Whether to ask user to confirm initial install. Default `true`.

--- Add plugin to current session
---
--- - For each specification check that plugin exists on disk in |vim.pack-directory|:
---     - If exists, check if its `src` is the same as input. If not - delete
---       immediately to clean install from the new source. Otherwise do nothing.
---     - If doesn't exist, install it by downloading from `src` into `name`
---       subdirectory (via partial blobless `git clone`) and update revision
---       to match `version` (via `git checkout`). Plugin will not be on disk if
---       any step resulted in an error.
--- - For each plugin execute |:packadd| (or customizable `load` function) making
---   it reachable by Nvim.
---
--- Notes:
--- - Installation is done in parallel, but waits for all to finish before
---   continuing next code execution.
--- - If plugin is already present on disk, there are no checks about its current revision.
---   The specified `version` can be not the one actually present on disk.
---   Execute |vim.pack.update()| to synchronize.
--- - Adding plugin second and more times during single session does nothing:
---   only the data from the first adding is registered.
---
--- @param specs (string|vim.pack.Spec)[] List of plugin specifications. String item
--- is treated as `src`.
--- @param opts? vim.pack.keyset.add
function M.add(specs, opts)
  vim.validate('specs', specs, vim.islist, false, 'list')


---

## Assistant

_Thinking:_

If all plugins preinstalled as directories in XDG_DATA_HOME/site/pack/core/opt with lockfile present, vim.pack on first call sees installed dirs, matches lock entries, no git needed, no network. But lock_repair only if bad lock (missing rev/src). Lockfile has all. However if data dir is in store read-only, lockfile in store config read-only, lock_write might be invoked if needs_lock_write true. If specs have versions in lockfile already matching? Let's see nvim-pack-lock.json entries have `rev`, `src`, `version` (only some with version? blink has "version": "1.0.0 - 2.0.0", treesitter version "'main'", etc.) Spec version in Lua: treesitter version = 'main' but lockfile has "'main'" (quoted string serialization), blink version is vim.version.range('^1') and lockfile has "1.0.0 - 2.0.0" range maybe tostring matches? On add, needs_lock_write = p_lock.version ~= p.spec.version. If p_lock.version deserialized: string "'main'" becomes string "main"; spec version = "main" matches. Blink lock version "1.0.0 - 2.0.0" parsed to VersionRange; spec version vim.version.range('^1') -> comparing tables by identity? `p_lock.version ~= p.spec.version` true always for different range tables, so needs_lock_write true. That writes lockfile. If config read-only it fails. Also data dir store read-only: vim.pack calls mkdir plug dir p, lock sync dir traversal okay, build hooks? PackChanged not triggered for preinstalled plugins. Build state not checked/built because build is tied to PackChanged install/update only. Prebuilt plugins could have builds done at package build time. But lockfile needs be writable? Could set `vim.o.packlockfile` to writable state/data path via wrapper `--cmd` (before init?) or init wrapper. Also set XDG_DATA_HOME? If package sets data dir store, plugin update installs impossible, and runtime writes session/state maybe separate. Could copy plugins to user data on first launch or keep immutable plugins in package runtimepack / load via `packpath` rather than vim.pack directory.

Let's think about design options:

1. Minimal wrapper package: package `nvim` (or `nvim-config`/`magi-nvim`) wraps neovimNightly with an environment so nvim uses bundled config:
   - Bundle config via symlink/copy in store under `$out/etc/xdg/nvim` (or `$out/share/nvim-config/nvim`?).
   - Wrapper script `bin/nvim` sets `XDG_CONFIG_HOME=$out/etc/xdg` and maybe `NVIM_APPNAME=...` to avoid touching user config? But user says "run it from any setup using nix run or nix shell." Could mean in any project/host without Magi installed (not necessarily isolated from existing config, but definitely should use this config). `nix run` executes nvim; `nix shell` provides nvim and dependencies. Likely they want standalone environment with config and all its deps, not plugin preinstallation? Need maybe called `nvim` package, `nix run .#nvim` launches config. Could also provide a devshell-like `nix shell .#nvim` where `nvim` uses bundled config.
   - Dependencies: include runtime deps (fzf, fd, rg, git, compilers, etc.) in wrapper PATH/closure as existing module. Maybe only core plus LSP? They said "from any setup" implies self-contained, so include all tools already listed in modules/editors/vim.nix. Could reuse a shared list? Avoid duplication maybe factor dependency list into nix module or package. Or package exposes `runtimeDeps` used by module. But plan could mention reuse to prevent drift. Actually module/editors/vim.nix already has giant list. Package can replicate or factor out. Since vim.nix imports self.packages? It has self. Could use package's dependency list? Maybe define `packages/nvim.nix` with all deps and module use its `passthru.runtimeDeps`? But packages in module NixOS user.packages expect direct packages. Could wrap or keep both? Better factor helper maybe not necessary. We need plan discuss.

   - The config's plugin management: on first run vim.pack will prompt install and clone all ~50 plugins from GitHub; build tools included in wrapper PATH. Is that acceptable? "Wrap config/nvim in a way I can run it from any setup using nix run or nix shell" maybe wrapping just config with nvim + deps, letting vim.pack manage plugins as normal. But "from any setup" could mean nix run without any dotfiles, fresh data dir, and plugins auto-install on first launch. Since vim.pack has prompt; still works. But package should likely provide config and deps, not pre-vendor plugins? Yet Nix users may expect fully pinned plugins from lockfile fetched at build time, offline start, no network. Need infer from repo style and comments. They use nightly neovim and vim.pack, likely prefer builtin plugin manager rather than nixpkgs neovim plugin management. The module explicitly relies on vim.pack online install with build tools. A wrapped standalone package could mirror that: wrap neovim and config, include dependencies, but plugins install to user's data path. However `nix run .#nvim` would clone into user's `~/.local/share/nvim/site/pack/core/opt`, potentially collide with their regular nvim config using same NVIM_APPNAME. Isolated appname would be better. If wrapper sets `NVIM_APPNAME=nvim-magi` and XDG_CONFIG_HOME... then data goes `~/.local/share/nvim-magi/site/pack/core/opt` and doesn't collide. But lockfile at `$XDG_CONFIG_HOME/nvim-magi/nvim-pack-lock.json`? If config store read-only, vim.pack writes lockfile on startup (at least maybe when versions mismatch or install), failing. Could copy config to user's config dir on first run? Or symlink config files into writable user config? Wrapper script could manage mutable copy under `$XDG_CONFIG_HOME/nvim-magi`? Hmm.

Maybe prefer pre-fetch all plugins into package's data dir (`$out/share/nvim/site/pack/core/opt`) and lockfile readonly; then set `XDG_DATA_HOME`? But need writable data dir for user session/state/plugin update? Could use symlinkFarm selective: `$out/share/...` plugins read-only but XDG_DATA_HOME can't be store due to state writes? Actually `stdpath('data')` used for session dir and plugin root; session writes `~/.local/share/nvim/session` (through session.lua using stdpath data). If XDG_DATA_HOME set to store, cannot write session. Could only alter `packpath` via wrapper? Or set config `vim.pack` root to store? Maybe package puts plugins in `runtimepack` shipped via wrapper's rtp? Vim packages can live in `$VIMRUNTIME/pack/*/opt`? Or add via `-c 'set packpath+=...'`. But config's `utils.pack.root()` assumes `stdpath('data')/site/pack/core/opt` and vim.pack manages there; if plugin path is store and not in that dir, vim.pack will still think missing and try install. Could modify config to support Nix-provided plugin dir? Or pre-populate store dir and symlink? Let's examine vim.pack assumptions and possible wrapper environment.

Actually XDG_DATA_HOME can be set to a package-controlled dir? Neovim writes state/cache to user; stdpath('data') is used for pack dir, sessions (session.lua), dap bash paths read-only, maybe others. Could set `XDG_DATA_HOME=$out/share` so data site pack is store; then sessions fail write. Could override session dir via config but not ideal. Could copy/link only site/pack? XDG_DATA_HOME can't separate plugin dir from data. Could set `packpath` to include store dir and use `--cmd`? vim.pack will still inspect stdpath data lock sync. Could set `vim.o.packlockfile` to a writable copy in state dir and plugin root... but get_plug_dir hardcoded stdpath data. Unless create writable overlay/copy of plugin dirs on first run in user data. This is common pattern: package bundles config and preinstalled plugins, wrapper on first run copies/symlinks? But symlinks read-only may cause plugin build state? Build artifacts could be prebuilt in store and readonly works for reading; but some plugins may try write in their directories (e.g., treesitter parser install, LuaSnip? markdown preview app already built). Also Session? Data home normal then good. We can onion: wrapper prepares a persistent data dir with symlinks to store plugin dirs? vim.pack requires plugin dirs be real directories? lock_sync iterates names and checks type directory; symlink fs_type from vim.fs.dir? uv.fs_scandir returns type link maybe. So symlink maybe considered not directory and removed! Copying 50 plugin directories on first launch is expensive but maybe doable; and build artifacts in store preserved by copying, but user updates via vim.pack would edit copy. Could instead skip vim.pack network/management when plugins packaged: modify config to detect env / Nix plugin dir and use packadd from store? But package should perhaps not modify config behavior. Could use a Nix-provided wrapper `init.lua` that sets runtimepath? Not trivial because config uses stdpath config and vim.pack.

Alternative use Nix to produce a *fully self-contained* neovim package with config and plugins via `wrapNeovimUnstable`? But comment says wrapper exports VIMINIT and breaks config's discovery. However Neovim's `wrapNeovimUnstable` can accept `vimrc`? It wraps with wrapper and sets VIMINIT. Could customize wrapper not set VIMINIT, set `XDG_CONFIG_HOME`. Also `neovimUtils.makeNeovimConfig` can configure plugin packages (startPlugins etc.) but this config uses spec files and vim.pack, so plugin code is expected at data dir and specs `vim.pack.add` add them. If we place third-party plugin repositories into `$out/share/nvim/site/pack/core/opt` and set `XDG_DATA_HOME=$out/share`? As noted session writes issue. Could set `XDG_DATA_HOME` to a wrapper-generated dir that includes store symlinks? Maybe use `NVIM_APPNAME` and HOME? Let's understand Neovim stdpath: `stdpath('data')` defaults `$XDG_DATA_HOME/nvim`; `stdpath('config')` defaults `$XDG_CONFIG_HOME/nvim`; appname suffix if NVIM_APPNAME. Could wrapper set XDG_CONFIG_HOME and XDG_DATA_HOME to store only; but nvim uses stdpath('state') for shada? `$XDG_STATE_HOME/nvim`. Sessions in data would fail if store. Could adjust session.lua? Maybe package could set `XDG_DATA_HOME` to `$out/share` for plugin and config then session dirs read-only. Not acceptable.

Could create writable data path once via a wrapper script:
- Package stores config read-only and plugins read-only (all fetched via Nix at build, pinned to lock revs, built).
- Wrapper on run ensures `$XDG_DATA_HOME/nvim-magi/site/pack/core/opt` exists; copies? Maybe symlink plugin dirs; but `vim.pack` dir traversal may reject symlinks. Actually check: `vim.fs.dir` uses uv.fs_scandir; symlinks return 'link' or follow? Let's test quickly with lua? Not needed. From Neovim docs fs.dir returns type "link" for symlinks. Then lock_sync treats installed[name] ~= 'directory' as bad plugin and deletes symlink. So no.
- Could modify config's `utils.pack.root()` to respect an env var e.g. `MINIMAL_PACK_ROOT` pointing to store plugin dir, and disable vim.pack network management? Still vim.pack expects lockfile etc; but if plugin dir exists with lock entries, it won't install. If directory is store read-only, lock_sync mkdir existing succeeds (mkdir -p? vim.fn.mkdir(path,'p') probably if exists returns 0? Let's check; lock_write only if lockfile changes/repair. Need place lockfile writable or skip version comparison by ensuring equality? In read-only store can't write. Could set `vim.o.packlockfile` to user state path with copy of lock. Also vim.pack.add only calls lock_write when needs_lock_write: comparing versions tricky; writable lock copy solves. But plugin dir in store read-only; lock_sync no repairs because lock matches; no removes. `M.add` checks installed (exists in lock plugin map regardless disk!) wait p.info.installed = plugin_lock.plugins[name] ~= nil, and lock_read ensures lockfile loaded; installed plugin dirs exist. No writes to plugin dirs. Build events not fired because add's plugs_to_install none; build only PackChanged. Prebuilt plugins good. Updates from config's <Leader>Pu would try git fetch in read-only store and fail; maybe acceptable or override lock path? Better package note updates disabled / use nix flake update? But not necessarily requirement. Could instead put plugin dir under normal user data and copy on first launch. Then vim.pack treats as user managed git repos; build states? Need .git for update; store repos can include .git? Nix fetchGit source doesn't include .git, so lock repair not triggered because lockfile has rev and src. vim.pack does not need .git for startup. Updates would fail without .git anyway. Prebuild handled in package.

But maybe over-engineering; user may want a simple `nix run` wrapping config and deps, letting vim.pack install plugins as normal into isolated appname. Need determine likely intended based on wording: "Wrap @config/nvim/ in a way I can run it from any setup using 'nix run' or 'nix shell'." They explicitly say wrap config/nvim. Maybe they want package accessible from any machine/setup without full Magi system. E.g. `nix run github:gersonfaneto/Magi#nvim` to use their Neovim on another machine; or `nix shell` to get neovim + config + LSPs. Since "any setup" suggests standalone package with all dependencies. They attach directory. Could be asking plan; we should propose design and ask clarifying question about plugin prebundling.

Let's also inspect README/AGENTS maybe no mention nvim package; check flake package naming conventions and mainProgram. Also nix run app? Packages automatically exposed via packages; `nix run .#nvim` works if meta.mainProgram = "nvim". No explicit apps needed. `nix shell` would put `nvim` (or maybe also expose helpers?) into PATH. If wrapper is named `nvim` package `nvim` maybe shadows regular. Maybe package name `nvim-config` or `nvim-magi` with binary `nvim`? `nix run .#nvim` natural. Could name `nvim-magi`? Need ask or propose. Let's explore existing module for theme ink dependency. Standalone package won't have generated ink colorscheme but default fallback exists; theme pipeline outputs ink to user data site/colors from Magi only. Could package include theme? Maybe not; default scheme works. Also config depends on environment `DOTFILES_HOME` for some LSP config optional; should fallback okay. `jupytext` requires pynvim, etc. All deps list from vim.nix.

Need examine plugin lockfile mismatch: nvim-pack-lock.json entries count 49? Specs src URLs 41 external maybe optional? Let's compare. Also check plugin optional/builtin specs. Prebundling all lockfile plugins requires handling build commands:
- blink.cmp cargo build --release requires cargo/rustc; could prebuild in Nix derivation or leave to vim.pack (PackChanged not triggered if pre-installed, so need build during package build). It may network? blink repo might vendor? Cargo build maybe downloads crates via Cargo.lock? Nix builder no network; need cargoHash/vendor or build with deps. Complex but doable with `cargoDeps`? Or don't prebuild; wrappers can pre-vendor sources and allow first-run build? Build hook's PackChanged runs only on install, so if preinstalled it won't build. Could trigger build manually? Could modify package to set state built files? Or wrapper script run nvim headless to install/build? No network in build. Nix sandbox has no network; cargo build needs vendored deps. Could use rustPlatform/cargoLock etc. Too much. markdown-preview `npm install` needs network; cannot build in Nix sandbox unless fetch npm deps. LuaSnip `make install_jsregexp` needs compiler but likely no network; nvim-treesitter build downloads parsers via network. So full offline prebundled plugins + build is a significant project. The existing config relies on online vim.pack for builds. So likely plan should not attempt prebuilding all plugins; wrapper can include toolchains and let vim.pack install/build on first launch. Or pre-fetch plugin *repos* only and still trigger builds? If preinstalled, no install event/build. Could maybe use `--cmd` to populate data? Or package can set up a copy of plugin sources into user data without lockfile? Then lock_read seeing lockfile? Hmm if plugin dir exists but not in lockfile, lock_sync adds plugin_lock entry {} and then considers bad lock and tries lock_repair running git remote, fails no .git. Could include lockfile and trigger build via pack events? Maybe patch config to build on load if needed? Not great.

The straightforward Nix package:
```
{ lib, stdenvNoCC, writeShellApplication, neovim-nightly, ... }:
let
  config = ../config/nvim;
  deps = [...];
  wrapper = pkgs.writeShellApplication {
    name = "nvim"; # package pname maybe nvim-magi
    runtimeInputs = deps ++ [ neovimNightly ];
    text = ''
      export XDG_CONFIG_HOME="${config-parent}"
      export NVIM_APPNAME="nvim-magi" # maybe
      exec ${neovimNightly}/bin/nvim "$@"
    '';
  };
in symlinkJoin or runCommand ...
```
But need config at `$XDG_CONFIG_HOME/$NVIM_APPNAME`. Store path `$out/etc/xdg/nvim-magi` symlink to `${../config/nvim}`? Symlink inside store okay. If set XDG_CONFIG_HOME to `$out/etc/xdg`, nvim reads `$out/etc/xdg/nvim-magi/init.lua`. `nvim-pack-lock.json` there; plugin data at `$XDG_DATA_HOME/nvim-magi/...` (user writable). vim.pack on first launch writes lockfile to `$XDG_CONFIG_HOME/nvim-magi/nvim-pack-lock.json` which is in store, read-only! Need fix. vim.pack on first startup:
- lock_read: reads lockfile from store (good)
- lock_sync: plug dir user data; not exist -> mkdir; installed = {}; for each lock plugin not installed => to_install all; install via git clone to user data. It uses spec from user's add specs (passed in lock_read confirm, specs? Wait first call from utils.pack.add calls `pack_add(specs_registry)` which potentially all specs? In core/pack.lua utils.pack.add is called with builtin first, so first `vim.pack.add` includes builtins only? No `M.add` filters out builtin before pack_add? In utils.pack.add, builtins handled separately then `elseif ... table.insert(specs, spec)` external; if specs empty pcall not called. First call builtin specs => specs table empty => no vim.pack.add, so lock_read not called. Then external start specs call vim.pack.add; lock_read(specs). Good.)
- After install, M.add loops needs_lock_write: p_lock.version ~= p.spec.version; for blink range mismatch likely true, and installing new plugins sets needs_lock_write true anyway => calls lock_write to `$XDG_CONFIG_HOME/nvim-magi/nvim-pack-lock.json` read-only store => error EROFS? `uv.fs_open(...,'w')` fails. So readonly config breaks first install. Could set `vim.o.packlockfile` to writable path in wrapper? Option must be set before first usage of vim.pack; wrapper can pass `--cmd 'let g:...'`? packlockfile is an option, can pass `--cmd "set packlockfile=..."`? Needs path not XDG env? `:set packlockfile=$XDG_STATE_HOME/...` expands env. Wrapper could set env and use `--cmd 'set packlockfile=...'`. But then config's lockfile is not used; first run writes new lock from specs versions not pinned revisions (because lock absent) — not ideal. Could copy lockfile to writable location on first run via wrapper if absent, then point packlockfile there. E.g. `$XDG_STATE_HOME/nvim-magi/nvim-pack-lock.json` seeded from package lock; wrapper:
```
state=...; [ -f "$state/nvim-pack-lock.json" ] || cp ${config}/nvim-pack-lock.json "$state/nvim-pack-lock.json"
exec nvim --cmd "set packlockfile=$state/nvim-pack-lock.json" ...
```
But option default value has `$XDG_CONFIG_HOME` expanded with set_env; path with spaces need escaping. Could use `--cmd "lua vim.o.packlockfile = vim.env.MAGI_NVIM_LOCK"`? Must be before first vim.pack usage; `--cmd` runs before init. `vim.go.packlockfile` I think set option; `--cmd "let &packlockfile=..."`. Or patch config? Better package can include a wrapper init? But easier copy entire config to writable user data? no, live config edits are desired maybe from source? Wait standalone package uses snapshot from flake; fine read-only. Lockfile should be writable to allow updates. Seeding lock to state path works.

Also plugin install writes to `~/.local/share/nvim-magi/site/pack/core/opt`, good isolated. Builds happen there; toolchain PATH included. `XDG_CONFIG_HOME` override means child processes inside nvim (git config? e.g. `git` reads `$XDG_CONFIG_HOME/git/config`, so setting XDG_CONFIG_HOME to store would prevent user's git config from loading! That's bad for git integration/fugitive etc. Also other tools read XDG_CONFIG_HOME. Need avoid overriding XDG_CONFIG_HOME globally if possible. Could wrapper set config via NVIM_APPNAME without XDG_CONFIG_HOME? NVIM_APPNAME only changes app name suffix under config home. Could put config in user's config home? no. Could use environment variable not enough because nvim expects `~/.config/nvim/init.lua`. Another approach: set `XDG_CONFIG_HOME` only for nvim process; child processes inherit it. Could use `env` wrapper? Nvim spawns git with current env. Could wrapper invoke nvim with `-u $config/init.lua` and modify config to find config root via `$MYVIMRC` or runtimepath / env, not stdpath config. But maybe simpler: Neovim supports `--cmd` setting runtimepath; init.lua can be sourced with `-u`. Does `-u /path/init.lua` add `/path` to runtimepath? Not automatically, but `--cmd "set rtp^=/path"` maybe. stdpath('config') remains `~/.config/nvim` though; config's pack.lua uses stdpath config to locate specs. We can modify config/nvim to resolve its own root independent of stdpath config, e.g.:
```
local config_path = vim.env.NVIM_CONFIG_ROOT or vim.fn.stdpath('config')
```
and same in im/backends init; or use `debug.getinfo` relative to module. Then wrapper sets `NVIM_CONFIG_ROOT=$out/share/nvim-config` and uses `-u $NOTES/init.lua`, add runtimepath via `--cmd "set rtp^=$dir"` and `--cmd "set rtp+=$dir/after"`? Neovim startup normally includes config dir in runtimepath since stdpath config is on rtp. With `-u` does it still include user config dir? Yes probably default rtp includes ~/.config/nvim even if -u other file; that's undesirable (user config's after/lsp could load?) We can pass `--clean`? But --clean disables plugins and config? `--clean` sets rtp but still allows `-u`? `nvim --clean -u file` maybe starts with clean rtp but sources file, user config not loaded? Need verify. Or set XDG_CONFIG_HOME just while nvim starts? Child issue only if inherited to subprocesses; wrapper can't unset for children after nvim resolves config. Could set XDG_CONFIG_HOME for nvim but override child env via `vim.env.XDG_CONFIG_HOME = original` at start of init? Yes! Wrapper can pass original XDG_CONFIG_HOME in another var, then config or `--cmd` restores `vim.env.XDG_CONFIG_HOME` before spawning processes; but at nvim startup XDG_CONFIG_HOME already used to compute stdpath? `stdpath('config')` uses env dynamically or cached? Hmm could modify env inside init before any stdpath calls? init.lua starts and first calls require minimal.core.pack which uses stdpath. Could in package wrapper pass `--cmd "lua vim.env.XDG_CONFIG_HOME=..."` after initial startup; does stdpath config update? `stdpath` computed C function probably reads env each call? But also runtime path initialization occurs before init.lua, loading config dirs from XDG_CONFIG_HOME. It may work if `--cmd` restores env after init runtime dirs computed? Risk. Or wrapper sets `NVIM_APPNAME=nvim-magi`, and creates symlink? Another option XDG_CONFIG_HOME wrapper but include user's existing config dir in `--cmd`? no, mixing.

Better approach modify config to use a wrapper env var for its root and pass `-u`/rtp flags. Let's explore how Neovim `-u` affects runtimepath and stdpath. Test with temp config. We can run nvim --clean --headless -u /tmp/test/init.lua and print stdpath('config'), rtp, myvimrc. Let's test.

**Tool: shell**

**Input:**
```json
{
  "command": "mkdir -p /tmp/opencode/nvimtest && cat > /tmp/opencode/nvimtest/init.lua <<'EOF'\nprint('MYVIMRC=' .. tostring(vim.env.MYVIMRC))\nprint('config=' .. vim.fn.stdpath('config'))\nprint('data=' .. vim.fn.stdpath('data'))\nprint('rtp=' .. vim.o.rtp)\nprint('packpath=' .. vim.o.packpath)\nEOF\nnvim --clean --headless -u /tmp/opencode/nvimtest/init.lua +qa 2>&1 | head -20; echo ===; nvim --headless -u /tmp/opencode/nvimtest/init.lua +qa 2>&1 | head -20"
}
```

MYVIMRC=nil
config=/home/gerson/.config/nvim
data=/home/gerson/.local/share/nvim
rtp=/etc/xdg/nvim,/home/gerson/.local/share/flatpak/exports/share/nvim/site,/var/lib/flatpak/exports/share/nvim/site,/usr/local/share/nvim/site,/usr/share/nvim/site,/usr/share/nvim/runtime,/usr/lib64/nvim,/usr/share/nvim/site/after,/usr/local/share/nvim/site/after,/var/lib/flatpak/exports/share/nvim/site/after,/home/gerson/.local/share/flatpak/exports/share/nvim/site/after,/etc/xdg/nvim/after
packpath=/etc/xdg/nvim,/home/gerson/.local/share/flatpak/exports/share/nvim/site,/var/lib/flatpak/exports/share/nvim/site,/usr/local/share/nvim/site,/usr/share/nvim/site,/usr/share/nvim/runtime,/usr/lib64/nvim,/usr/share/nvim/site/after,/usr/local/share/nvim/site/after,/var/lib/flatpak/exports/share/nvim/site/after,/home/gerson/.local/share/flatpak/exports/share/nvim/site/after,/etc/xdg/nvim/after
===
MYVIMRC=nil
config=/home/gerson/.config/nvim
data=/home/gerson/.local/share/nvim
rtp=/home/gerson/.config/nvim,/etc/xdg/nvim,/home/gerson/.local/share/nvim/site,/home/gerson/.local/share/flatpak/exports/share/nvim/site,/var/lib/flatpak/exports/share/nvim/site,/usr/local/share/nvim/site,/usr/share/nvim/site,/usr/share/nvim/runtime,/usr/lib64/nvim,/usr/share/nvim/site/after,/usr/local/share/nvim/site/after,/var/lib/flatpak/exports/share/nvim/site/after,/home/gerson/.local/share/flatpak/exports/share/nvim/site/after,/home/gerson/.local/share/nvim/site/after,/etc/xdg/nvim/after,/home/gerson/.config/nvim/after
packpath=/home/gerson/.config/nvim,/etc/xdg/nvim,/home/gerson/.local/share/nvim/site,/home/gerson/.local/share/flatpak/exports/share/nvim/site,/var/lib/flatpak/exports/share/nvim/site,/usr/local/share/nvim/site,/usr/share/nvim/site,/usr/share/nvim/runtime,/usr/lib64/nvim,/usr/share/nvim/site/after,/usr/local/share/nvim/site/after,/var/lib/flatpak/exports/share/nvim/site/after,/home/gerson/.local/share/flatpak/exports/share/nvim/site/after,/home/gerson/.local/share/nvim/site/after,/etc/xdg/nvim/after,/home/gerson/.config/nvim/after


**Tool: shell**

**Input:**
```json
{
  "command": "mkdir -p /tmp/opencode/xdg/nvim-magi && cp /tmp/opencode/nvimtest/init.lua /tmp/opencode/xdg/nvim-magi/init.lua && XDG_CONFIG_HOME=/tmp/opencode/xdg NVIM_APPNAME=nvim-magi nvim --headless +qa 2>&1 | head -20; echo ===; nvim --headless --cmd 'lua print(\"cmd config=\" .. vim.fn.stdpath(\"config\"))' -u /tmp/opencode/nvimtest/init.lua +qa 2>&1 | head -20"
}
```

MYVIMRC=/tmp/opencode/xdg/nvim-magi/init.lua
config=/tmp/opencode/xdg/nvim-magi
data=/home/gerson/.local/share/nvim-magi
rtp=/tmp/opencode/xdg/nvim-magi,/etc/xdg/nvim-magi,/home/gerson/.local/share/nvim-magi/site,/home/gerson/.local/share/flatpak/exports/share/nvim-magi/site,/var/lib/flatpak/exports/share/nvim-magi/site,/usr/local/share/nvim-magi/site,/usr/share/nvim-magi/site,/usr/share/nvim/runtime,/usr/lib64/nvim,/usr/share/nvim-magi/site/after,/usr/local/share/nvim-magi/site/after,/var/lib/flatpak/exports/share/nvim-magi/site/after,/home/gerson/.local/share/flatpak/exports/share/nvim-magi/site/after,/home/gerson/.local/share/nvim-magi/site/after,/etc/xdg/nvim-magi/after,/tmp/opencode/xdg/nvim-magi/after
packpath=/tmp/opencode/xdg/nvim-magi,/etc/xdg/nvim-magi,/home/gerson/.local/share/nvim-magi/site,/home/gerson/.local/share/flatpak/exports/share/nvim-magi/site,/var/lib/flatpak/exports/share/nvim-magi/site,/usr/local/share/nvim-magi/site,/usr/share/nvim-magi/site,/usr/share/nvim/runtime,/usr/lib64/nvim,/usr/share/nvim-magi/site/after,/usr/local/share/nvim-magi/site/after,/var/lib/flatpak/exports/share/nvim-magi/site/after,/home/gerson/.local/share/flatpak/exports/share/nvim-magi/site/after,/home/gerson/.local/share/nvim-magi/site/after,/etc/xdg/nvim-magi/after,/tmp/opencode/xdg/nvim-magi/after
===
cmd config=/home/gerson/.config/nvim
MYVIMRC=nil
config=/home/gerson/.config/nvim
data=/home/gerson/.local/share/nvim
rtp=/home/gerson/.config/nvim,/etc/xdg/nvim,/home/gerson/.local/share/nvim/site,/home/gerson/.local/share/flatpak/exports/share/nvim/site,/var/lib/flatpak/exports/share/nvim/site,/usr/local/share/nvim/site,/usr/share/nvim/site,/usr/share/nvim/runtime,/usr/lib64/nvim,/usr/share/nvim/site/after,/usr/local/share/nvim/site/after,/var/lib/flatpak/exports/share/nvim/site/after,/home/gerson/.local/share/flatpak/exports/share/nvim/site/after,/home/gerson/.local/share/nvim/site/after,/etc/xdg/nvim/after,/home/gerson/.config/nvim/after
packpath=/home/gerson/.config/nvim,/etc/xdg/nvim,/home/gerson/.local/share/nvim/site,/home/gerson/.local/share/flatpak/exports/share/nvim/site,/var/lib/flatpak/exports/share/nvim/site,/usr/local/share/nvim/site,/usr/share/nvim/site,/usr/share/nvim/runtime,/usr/lib64/nvim,/usr/share/nvim/site/after,/usr/local/share/nvim/site/after,/var/lib/flatpak/exports/share/nvim/site/after,/home/gerson/.local/share/flatpak/exports/share/nvim/site/after,/home/gerson/.local/share/nvim/site/after,/etc/xdg/nvim/after,/home/gerson/.config/nvim/after


---

## Assistant

_Thinking:_

Interesting with `-u` and no --clean, MYVIMRC=nil? Because sourced with -u, vim.env.MYVIMRC only set when user config? wait output says nil though rtp includes ~/.config/nvim. It did load -u file? yes probably. But user's ~/.config/nvim on rtp; after/ files could leak. XDG_CONFIG_HOME approach cleanly isolates.

Can wrapper set XDG_CONFIG_HOME only for startup and restore for subprocesses? Test if changing vim.env.XDG_CONFIG_HOME in init affects stdpath? If we set at very top via `--cmd`:
`nvim --cmd 'lua vim.env.XDG_CONFIG_HOME = "/home/gerson/.config"' ...` with XDG_CONFIG_HOME wrapper set; does stdpath('config') still point package path because computed at startup? Let's test. Also children inherit restored value. And stdpath is likely cached. Let's run test.

**Tool: shell**

**Input:**
```json
{
  "command": "XDG_CONFIG_HOME=/tmp/opencode/xdg NVIM_APPNAME=nvim-magi nvim --headless --cmd 'lua vim.env.XDG_CONFIG_HOME=\"/home/gerson/.config\"' +'lua print(\"config=\"..vim.fn.stdpath(\"config\")); print(\"env=\"..vim.env.XDG_CONFIG_HOME); print(vim.fn.system({\"sh\",\"-c\",\"echo child=$XDG_CONFIG_HOME\"}))' +qa 2>&1 | head -20"
}
```

config=/home/gerson/.config/nvim-magi
env=/home/gerson/.config
child=/home/gerson/.config



**Tool: shell**

**Input:**
```json
{
  "command": "cat > /tmp/opencode/nvimtest/init.lua <<'EOF'\nvim.env.XDG_CONFIG_HOME = '/home/gerson/.config'\nprint('config=' .. vim.fn.stdpath('config'))\nprint('env=' .. vim.env.XDG_CONFIG_HOME)\nprint(vim.fn.system({'sh','-c','echo child=$XDG_CONFIG_HOME'}))\nEOF\nXDG_CONFIG_HOME=/tmp/opencode/xdg NVIM_APPNAME=nvim-magi nvim --headless +qa 2>&1 | head -20"
}
```

MYVIMRC=/tmp/opencode/xdg/nvim-magi/init.lua
config=/tmp/opencode/xdg/nvim-magi
data=/home/gerson/.local/share/nvim-magi
rtp=/tmp/opencode/xdg/nvim-magi,/etc/xdg/nvim-magi,/home/gerson/.local/share/nvim-magi/site,/home/gerson/.local/share/flatpak/exports/share/nvim-magi/site,/var/lib/flatpak/exports/share/nvim-magi/site,/usr/local/share/nvim-magi/site,/usr/share/nvim-magi/site,/usr/share/nvim/runtime,/usr/lib64/nvim,/usr/share/nvim-magi/site/after,/usr/local/share/nvim-magi/site/after,/var/lib/flatpak/exports/share/nvim-magi/site/after,/home/gerson/.local/share/flatpak/exports/share/nvim-magi/site/after,/home/gerson/.local/share/nvim-magi/site/after,/etc/xdg/nvim-magi/after,/tmp/opencode/xdg/nvim-magi/after
packpath=/tmp/opencode/xdg/nvim-magi,/etc/xdg/nvim-magi,/home/gerson/.local/share/nvim-magi/site,/home/gerson/.local/share/flatpak/exports/share/nvim-magi/site,/var/lib/flatpak/exports/share/nvim-magi/site,/usr/local/share/nvim-magi/site,/usr/share/nvim-magi/site,/usr/share/nvim/runtime,/usr/lib64/nvim,/usr/share/nvim-magi/site/after,/usr/local/share/nvim-magi/site/after,/var/lib/flatpak/exports/share/nvim-magi/site/after,/home/gerson/.local/share/flatpak/exports/share/nvim-magi/site/after,/home/gerson/.local/share/nvim-magi/site/after,/etc/xdg/nvim-magi/after,/tmp/opencode/xdg/nvim-magi/after


---

## Assistant

_Thinking:_

`--cmd` runs before config location resolution? Test shows config became /home/gerson/.config/nvim-magi, so stdpath reads env dynamically or before? Actually changing to /home/gerson/.config lost package config. So can't restore before stdpath calls. But could set at end of init.lua? Smaller window? Nvim sources init.lua; inside init could override env at top after initial runtimepath setup? Test second: init at /tmp/opencode/xdg/nvim-magi printed config? Output got weird because I overwrote init.lua with something printing? Wait second test overwrote /tmp/opencode/xdg/nvim-magi/init.lua? No I wrote /tmp/opencode/nvimtest/init.lua, not xdg. But output showed old init content? Actually earlier command copied? Hmm xdg init has old script. So ignore. Let's test in custom config path env restore after init starts. But we can modify init.lua maybe wrapper config sets env via a preloaded script? Better simply accept XDG_CONFIG_HOME override maybe child tools use config differently. User says any setup maybe okay, but git's global config typically at ~/.gitconfig not XDG. Some tools read XDG_CONFIG_HOME (e.g. nvim LSP servers maybe read user config? like ruff reads XDG_CONFIG_HOME? pyright? etc). Could be undesirable. Alternative use wrapper with `NVIM_APPNAME=nvim-magi` and place a symlink or copy? Config must be at `$XDG_CONFIG_HOME/nvim-magi`. Could create a wrapper temp dir? We could set XDG_CONFIG_HOME to a generated dir that symlinks package config as nvim-magi AND symlinks all original `$XDG_CONFIG_HOME` entries? Then operations reading git config etc. see user's config. Wrapper could create in runtime temp? Or use `$XDG_CONFIG_HOME` original via symlink farm including original config dirs and package config under nvim-magi? If a generated directory has symlinks for each top-level entry of user's XDG_CONFIG_HOME plus nvim-magi -> package config, then child tools see all user configs; but apps writing new configs in XDG_CONFIG_HOME would write into generated dir (could be persistent? create in user state or cache, degrade). We could use overlayfs? Not portable. Could wrapper restore env from within config after startup, once runtime dirs loaded. Let's test: create package config init.lua that at top does `if vim.env.NVIM_MAGI_XDG_CONFIG_HOME then vim.env.XDG_CONFIG_HOME = ... end`; need stdpath('config') still package path after changing env? Test with actual init script. In previous test changing env inside init (`cat > /tmp/opencode/nvimtest/init.lua`) wasn't used because we used XDG path containing old init. Let's test correct.

**Tool: shell**

**Input:**
```json
{
  "command": "mkdir -p /tmp/opencode/xdg2/nvim-magi && cat > /tmp/opencode/xdg2/nvim-magi/init.lua <<'EOF'\nprint('before config=' .. vim.fn.stdpath('config'))\nprint('before env=' .. tostring(vim.env.XDG_CONFIG_HOME))\nvim.env.XDG_CONFIG_HOME = '/home/gerson/.config'\nprint('after config=' .. vim.fn.stdpath('config'))\nprint('after env=' .. vim.env.XDG_CONFIG_HOME)\nprint(vim.fn.system({'sh','-c','echo child=$XDG_CONFIG_HOME'}))\nprint('rtp=' .. vim.o.rtp)\nEOF\nXDG_CONFIG_HOME=/tmp/opencode/xdg2 NVIM_APPNAME=nvim-magi nvim --headless +qa 2>&1 | head -20"
}
```

before config=/tmp/opencode/xdg2/nvim-magi
before env=/tmp/opencode/xdg2
after config=/home/gerson/.config/nvim-magi
after env=/home/gerson/.config
child=/home/gerson/.config

rtp=/tmp/opencode/xdg2/nvim-magi,/etc/xdg/nvim-magi,/home/gerson/.local/share/nvim-magi/site,/home/gerson/.local/share/flatpak/exports/share/nvim-magi/site,/var/lib/flatpak/exports/share/nvim-magi/site,/usr/local/share/nvim-magi/site,/usr/share/nvim-magi/site,/usr/share/nvim/runtime,/usr/lib64/nvim,/usr/share/nvim-magi/site/after,/usr/local/share/nvim-magi/site/after,/var/lib/flatpak/exports/share/nvim-magi/site/after,/home/gerson/.local/share/flatpak/exports/share/nvim-magi/site/after,/home/gerson/.local/share/nvim-magi/site/after,/etc/xdg/nvim-magi/after,/tmp/opencode/xdg2/nvim-magi/after


---

## Assistant

_Thinking:_

stdpath dynamic reads env, so after restore stdpath config changes -> core pack.lua called after config restoration would look at wrong path. Could avoid restore and modify config `pack.lua` to use a package path env or `$MYVIMRC` dir? But lots of config references stdpath config only core/pack and im/backends. Could make package wrapper env `NVIM_MAGI_CONFIG=...` and modify config to respect? But then user's config tree still works normally and package wrapper sets. However config is shared with Magi; adding support for wrapper root maybe clean. Alternatively no env restore, just override XDG_CONFIG_HOME and accept; but child LSPs may not see user's config. Better design perhaps wrapper uses `NVIM_APPNAME=nvim-magi` and creates a real user config directory symlink? Wait for `nix run` package using config snapshot from store; nvim requires stdpath config writable for lockfile only. Could set `XDG_CONFIG_HOME` to `$out/etc/xdg` and use `NVIM_APPNAME=nvim-magi`. Most environment inside nvim could see package XDG config; but maybe acceptable. Yet cleanest: make config self-locating independent of stdpath config, using `debug.getinfo` or `vim.env.MAGI_CONFIG_DIR`. Then wrapper can use `-u $config/init.lua`? Need runtimepath include config and after. We can pass `--cmd "set rtp^=$config"` and `--cmd "set rtp+=$config/after"` or use `vim.opt.rtp:prepend(M.config)` in init.lua? But helper files like `after/lsp` need runtimepath. Also `plugin/`/`colors/` etc. We could set `XDG_CONFIG_HOME` to parent during startup without NVIM_APPNAME? Wait could set `XDG_CONFIG_HOME` only for package config and restore after runtime dirs are found, but stdpath calls dynamic. Could override stdpath? Another approach wrapper launches nvim with `-u /path/init.lua` and env `XDG_CONFIG_HOME` untouched. Then config's own root must be known from `$MYVIMRC` (with -u maybe MYVIMRC? Our earlier test: `vim.env.MYVIMRC` nil when -u external? Actually first test `nvim --clean --headless -u ...` showed MYVIMRC=nil because `--clean`? Wait second with no --clean also MYVIMRC=nil? Output printed MYVIMRC=nil? It printed `MYVIMRC=nil`? Looking: first output had MYVIMRC=nil. Weird maybe `vim.env.MYVIMRC` isn't exported in nvim 0.13? `$MYVIMRC` maybe vim.fn.expand? Actually nvim sets `$MYVIMRC` only in some modes? Let's test `:echo $MYVIMRC` and `:lua print(vim.v.argv)`. But `debug.getinfo` in init could get script path. Or wrapper sets env `NVIM_MAGI_CONFIG_ROOT=$out/...`. That seems easy. Then modify config/nvim to prefer env root over stdpath config in pack.lua and im/backends/init.lua. Also lockfile: set `vim.o.packlockfile`? If config root store read-only, still issue. Package wrapper could copy lockfile to user state and pass env to config to set `vim.o.packlockfile` before pack.lua; or the wrapper uses `--cmd "lua vim.o.packlockfile=..."`? Option must be before first vim.pack usage; `--cmd` is fine to set path while not altering config root because we use env path for root. Then lib path still stdpath config? No if config root env is used.

And runtimepath: with `-u $config/init.lua`, default runtimepath includes user's `~/.config/nvim` as seen. That could load user's existing nvim plugin/after files alongside packaged config, violating standalone. Could launch with `--clean`? Test `nvim --clean -u /tmp/...` maybe rtp excludes user config but still sources init? Let's test.

**Tool: shell**

**Input:**
```json
{
  "command": "cat > /tmp/opencode/nvimtest/init.lua <<'EOF'\nprint('config=' .. vim.fn.stdpath('config'))\nprint('rtp=' .. vim.o.rtp)\nprint('MYVIMRC=' .. tostring(vim.env.MYVIMRC))\nprint('argv0=' .. vim.v.argv[1])\nprint('sourcing=' .. debug.getinfo(1,'S').source)\nEOF\nnvim --clean --headless -u /tmp/opencode/nvimtest/init.lua +qa 2>&1 | head -20; echo ===; nvim --headless --cmd \"set rtp^=/tmp/opencode/nvimtest\" --cmd \"set rtp+=/tmp/opencode/nvimtest/after\" -u /tmp/opencode/nvimtest/init.lua +qa 2>&1 | head -20"
}
```

config=/home/gerson/.config/nvim
rtp=/etc/xdg/nvim,/home/gerson/.local/share/flatpak/exports/share/nvim/site,/var/lib/flatpak/exports/share/nvim/site,/usr/local/share/nvim/site,/usr/share/nvim/site,/usr/share/nvim/runtime,/usr/lib64/nvim,/usr/share/nvim/site/after,/usr/local/share/nvim/site/after,/var/lib/flatpak/exports/share/nvim/site/after,/home/gerson/.local/share/flatpak/exports/share/nvim/site/after,/etc/xdg/nvim/after
MYVIMRC=nil
argv0=nvim
sourcing=@/tmp/opencode/nvimtest/init.lua
===
config=/home/gerson/.config/nvim
rtp=/tmp/opencode/nvimtest,/home/gerson/.config/nvim,/etc/xdg/nvim,/home/gerson/.local/share/nvim/site,/home/gerson/.local/share/flatpak/exports/share/nvim/site,/var/lib/flatpak/exports/share/nvim/site,/usr/local/share/nvim/site,/usr/share/nvim/site,/usr/share/nvim/runtime,/usr/lib64/nvim,/usr/share/nvim/site/after,/usr/local/share/nvim/site/after,/var/lib/flatpak/exports/share/nvim/site/after,/home/gerson/.local/share/flatpak/exports/share/nvim/site/after,/home/gerson/.local/share/nvim/site/after,/etc/xdg/nvim/after,/home/gerson/.config/nvim/after,/tmp/opencode/nvimtest/after
MYVIMRC=nil
argv0=nvim
sourcing=@/tmp/opencode/nvimtest/init.lua


---

## Assistant

_Thinking:_

`--clean -u` rtp clean (no user config) and still sources init? Output shows no error and sourcing line yes. Does --clean disable plugins? It sets `loadplugins` false? `--clean` implies `--noplugin`? In Neovim, --clean skips user config and plugins? It sets loadplugins false maybe; but config explicitly uses packadd, could still work? Actually --clean "Mimics a fresh install of Nvim" and skips plugin scripts. But vim.pack.add loading uses packadd; `:packadd` maybe still works even with loadplugins? User config probably needs built-in runtime plugin scripts? They disable many. Using --clean may disable plugin loading of site packages etc. Could test but maybe not desirable. Could use `-u` plus set `rtp` manually in init or `--cmd "set rtp=..."` to exclude user dirs. Easier wrapper sets `--cmd "set rtp=$config,...,$VIMRUNTIME,..."` maybe complexity with runtime paths. Or use `--clean` and see if config works; `--clean` might disable `loadplugins` but packadd explicit from utils.pack.load? In M.load uses `vim.cmd.packadd` (explicit) so maybe works. But default runtime plugins under `$VIMRUNTIME/plugin` not loaded? Config relies on some builtins like matchit disabled etc. Could test package prototype later, but plan can choose cleaner isolation via `XDG_CONFIG_HOME` wrapper which automatically sets rtp to package config and no user config, plus we can restore env for child processes by wrapper? There is env trick to restore for child processes only? Not easily. Could use config to store original XDG config and explicitly pass env to subprocess? Too broad. Or symlink farm? Hmm.

Maybe simplest accepted: XDG_CONFIG_HOME=$out/etc/xdg + NVIM_APPNAME=nvim-magi. Child processes inherit isolated XDG config, which is a downside. Could wrapper also set `XDG_CONFIG_DIRS`? Doesn't matter. We could create a wrapper dir at `$XDG_RUNTIME_DIR` or `$TMPDIR` with symlinks to original XDG_CONFIG_HOME contents plus nvim-magi; symlink farm generated on each launch cheaply? Actually original XDG_CONFIG_HOME usually `~/.config`; we could set XDG_CONFIG_HOME to `$out/etc/xdg` but include symlinks? Can't include user's dynamic config in store. Wrapper could create a temp dir with symlinks to each entry under real XDG_CONFIG_HOME and symlink `nvim-magi` to package config. Then set XDG_CONFIG_HOME to temp. This preserves read access to all user's configs for child tools; writes to existing config files via symlink traverse to original? If top-level dir symlinked to original, writing nested config works. New top-level dir created by child goes to temp (ephemeral) and disappears. Could be okay but overkill. Or use overlayfs FUSE not.

What about use `NVIM_APPNAME` only, and symlink config dir into user's config at runtime? Not good mutate user config. Could set `XDG_CONFIG_HOME` to a dir in user's cache (persistent wrapper-managed) that symlinks every entry from real XDG_CONFIG_HOME? Could wrapper ensure symlinks for nvim-magi and others; but if user's real `$XDG_CONFIG_HOME` is ~/.config, symlinking each entry into cache dir means tools writing existing config work; new entries created during session in wrapper dir not visible later. Minor. Probably not needed for plan? Maybe ask user how isolated.

Plugin strategy: Let's investigate whether nix package can prefetch plugins using `fetchgit` from lockfile automatically via `builtins.fromJSON` and `pkgs.fetchgit`? That gives source repos without .git, static, then config's vim.pack with lockfile present and data dir per-user? If we don't install to user data, could package set up plugin dir in store and config root env. But prebuilt plugin dirs need to be at stdpath('data')/site/pack/core/opt or config modified to use package plugin root. We could set `XDG_DATA_HOME=$out/share` and handle session writes? Maybe modify config? Or wrapper creates data dir? Let's think what "wrap" likely means in Nix parlance. Could be they want `nix run` to launch neovim with config and all deps; maybe plugins via vim.pack still download. Simpler, aligns existing architecture, avoids huge build complexity. But what if they expect nix shell to include config? `nix shell .#nvim` puts wrapper `nvim` in PATH. That wrapper with custom XDG_CONFIG_HOME/NVIM_APPNAME uses config.

Need maybe produce plan and ask if they want plugin metadata prefetch or use vim.pack online. But we should make a solid recommendation.

Let's inspect whether there is existing `nix run` app style e.g. packages names. `mapModules` packages include `theme-palettes`, etc. Package name from file e.g. `nvim.nix` yields `packages.<sys>.nvim`. Could be `nvim-config.nix` yields `nvim-config`. User says wrap config/nvim, run it using nix run/nix shell—probably package named `nvim` (binary `nvim`) so `nix run .#nvim` / `nix shell .#nvim`. Could conflict with nixpkgs `nvim` only in packages attr? no `self.packages.nvim` is ours. Need maybe also `apps.nvim`? `nix run .#nvim` resolves packages.<sys>.nvim if mainProgram set? Flake `nix run .#nvim` looks for apps then packages? Nix run can execute package if it's a package with bin matching? Actually `nix run .#nvim` expects flake output `packages.x86_64-linux.nvim` and runs its default program as long as package has `meta.mainProgram`; yes.

Could wrap using `symlinkJoin` of neovimNightly and wrapper? If package itself is neovimNightly wrapped, output bin should have nvim. Easiest `writeShellApplication` named nvim, package attr `nvim`. But wrapper needs all deps on PATH. Use `makeWrapper` on neovimNightly? If wrapping copied binary with makeWrapper, output might need preserve symlinks to nvim-0.13.0 etc. `symlinkJoin { paths = [ neovimNightly ]; postBuild = wrapProgram $out/bin/nvim ...}` maybe works. Or `writeShellScriptBin "nvim" ...` with PATH prepended and `exec ${neovimNightly}/bin/nvim "$@"`; simpler, but meta etc. For `nix shell`, package's `bin/nvim` works. Could package also expose `vi`/`vim`? Not necessary. Maybe name binary `nvim` exactly. Need handle GUI? no.

Wrapper environment details:
- Config location: avoid mutating user's config; use `XDG_CONFIG_HOME=$out/etc/xdg` and `NVIM_APPNAME=nvim-magi`? Wait if `NVIM_APPNAME=nvim-magi`, `$out/etc/xdg/nvim-magi` config, data `~/.local/share/nvim-magi`, state `~/.local/state/nvim-magi`, cache `~/.cache/nvim-magi`. This isolates from user's normal nvim and means both `nix shell .#nvim` while user has regular nvim works separate. But does config rely on NVIM_APPNAME naming? No. `vim.fn.stdpath('config')` points to package copy; config tree contains all. Lockfile read-only issue: need handle writable lockfile. Could set `-c`/`--cmd` `vim.o.packlockfile`? Config init executes before `-c` but after `--cmd`. Wrapper can pass `--cmd "set packlockfile=$lock"`? Environment expansion? Use `--cmd "let &packlockfile = '$lock'"` quoting? Or wrapper copies lockfile to `$XDG_STATE_HOME/nvim-magi/nvim-pack-lock.json` on first run and passes `--cmd "lua vim.o.packlockfile = vim.env.XDG_STATE_HOME .. '/nvim-magi/nvim-pack-lock.json'"`. Since NVIM_APPNAME gives state path? Need know state home default; wrapper can compute `${XDG_STATE_HOME:-$HOME/.local/state}/nvim-magi/nvim-pack-lock.json` and ensure dir/copy. But if wrapper sets `XDG_CONFIG_HOME=$out/etc/xdg` only for nvim, lock default path inside store; override with `--cmd`. Or easier modify config to set `vim.o.packlockfile` to state path if config root read-only? That changes config for every setup; maybe not desired. Could have wrapper copy the whole config dir to user's `$XDG_CONFIG_HOME/nvim-magi` on first run? Then lockfile and config writable and easier; no XDG_CONFIG_HOME override needed! Wrapper:
```
config_dir="${XDG_CONFIG_HOME:-$HOME/.config}/nvim-magi"
if [ ! -e "$config_dir/init.lua" ]; then
  mkdir -p "$(dirname "$config_dir")"
  cp -r ${config} "$config_dir"
  chmod -R u+w "$config_dir"
fi
export NVIM_APPNAME=nvim-magi
exec neovim "$@"
```
But subsequent package updates won't update copied config unless wrapper syncs (could compare hash/marker or use symlinks with copy of lock only). Copying config is cheap (~few files) but means changes to package not reflected; could do a manifest hash marker and recopy when package changes, preserving lockfile? More complex, but symlink individual files/dirs except lockfile? Config root contains lua, after etc. could symlink to store, init.lua symlink, lockfile copy. Wrapper can construct config dir with symlinks for each top-level entry and a real copy of lockfile; updates package would recreate? `ln -sfn` each run. But config writes? Only lockfile written (and maybe plugin data under data not config). This avoids overriding XDG_CONFIG_HOME, isolates NVIM_APPNAME in user's config dir, allows lockfile writable, child processes see real XDG_CONFIG_HOME, runtimepath clean (package config is stdpath config). Very neat! Need verify config doesn't write inside config dir besides lockfile. Search showed no writes to config path; only stdpath data/state/cache. Plugins might write their own? plugins installed in data. LuaSnip snippets? user snippets maybe generated? Check config uses stdpath config for res files read-only. `jupytext` writes cache. `session` writes data. Good.

However `nix run .#nvim` wrapper creates files under user's `~/.config/nvim-magi` (semi-hidden but okay). Could choose appname `magi`? `NVIM_APPNAME=nvim-magi` or `magi`? `stdpath("config")` = `$XDG_CONFIG_HOME/nvim-magi`. The wrapper generated/synlinked config dir under user's config home could be considered "setup". Alternative use `$XDG_STATE_HOME/magi/nvim-config` with XDG_CONFIG_HOME computed as that state dir? Can't set separate config root independent of XDG config home without env override. Unless use `-u` with root env modifications. Symlink farm in user config home seems robust.

But wait `NVIM_APPNAME` affects stdpath data too -> `~/.local/share/nvim-magi`, so plugins install isolated from user's normal nvim. Good. But polluting home with `nvim-magi` perhaps expected. Could instead normal `nvim` appname to share plugin installs with existing Magi? On Magi, home configLink nvim and default appname nvim; package wrapped standalone could use same data dir to reuse plugins? But "from any setup" maybe user would like separate from regular nvim? Existing module uses `nvim`; if package uses `nvim` appname, then on Magi it points to user's `~/.config/nvim` symlink (live checkout) not package config unless wrapper forces its own config. Symlink wrapper might overwrite or conflict with home-manager config symlink at ~/.config/nvim. So separate appname is safer (nvim-magi / magi-nvim). On Magi, `nvim` from system module already uses default appname and live config; package is for foreign setups. Separate data dir means plugin installs duplicated once but isolated. Could maybe use appname `nvim-magi` and on Magi user just uses system nvim not package.

Lockfile in copied/symlinked config dir: wrapper creates config dir entries symlinks to store config; lockfile? If lockfile symlink to store readonly, writes fail. So copy lockfile to writable path. Wrapper each run should ensure symlinks for files except nvim-pack-lock.json; maybe copy lock only if absent, so user updates preserved. Package update new lockfile won't propagate unless recreate; could use marker/version. Simpler wrapper could symlink config tree as `lua` etc and init.lua, and copy lockfile on first run. If flake package updated, plugins specs change but lock still old maybe vim.pack can update; user can `:packupdate`. Could overwrite lock each launch? That would revert updates and might fail if dirty; maybe compare package version marker in state. Could use a config dir under `$XDG_STATE_HOME/nvim-magi/config`? no stdpath always config home. Could use wrapper run as `XDG_CONFIG_HOME` generated but restore? Not.

Could instead keep lockfile writable copy in config dir and rewrite symlinks each launch; package lock only seeded if missing. That's okay. Maybe mention `:packupdate` to sync after package update. Or if wrapper manages lockfile with checksum marker, can replace when store lock changes while preserving user updates? Conflict. Not needed for plan.

Plugin preinstallation: if we don't preinstall, first launch prompts to install from network; wrapper must include `git` and build tools (existing list). It also needs `vim.pack` plugin dir detection: core/pack.lua checks `not vim.uv.fs_stat(utils.pack.root())`; plugin dir doesn't exist on fresh install => adds all specs including opt startup, triggers prompt install all at once. Fine. All builds use PATH from wrapper (cargo, make, node, python, gcc); markdown-preview `git restore .` requires git and `.git` yes clone has git. LuaSnip uses make maybe compiler. Treesitter build function calls update and install parsers? Need PATH tree-sitter and gcc. Works as existing module.

But `nix shell .#nvim` maybe user expects shell with `nvim` binary and config; yes wrapper. If they use `nix shell` then run `nvim`, wrapper creates its config setup. Good. If they run `nix run .#nvim -- file`, arguments forwarded.

What about the generated ink colorscheme? Package could maybe include theme pipeline? Not necessary; config restores last colorscheme maybe `ink` missing fallback? Check colorscheme restore autocmd. Could maybe default missing ink warns? Need inspect maybe colors/default.lua only; if saved colorscheme ink from prior setup, it might fail; no. Could include default only. Not critical but mention `ink` stays Magi/theme-module-only, default fallback used.

Could package share dependency list with module? Existing module list includes many optional LSPS. A standalone "run from any setup" should include core dependencies and maybe language servers? User may expect nvim config works fully with all LSP tools. The module list has curated LSP set; package should include same to be complete/self-contained. But size huge (rust-analyzer, clang-tools, qtdeclarative, etc.) and `nix run` downloads lots. Could split into package full vs minimal? Maybe package `nvim` includes basic tools and `nvim-full`? Need ask. They said "from any setup" likely wants all config deps. We can propose a single package with all dependencies currently in `modules/editors/vim.nix` and factor shared list to avoid drift. But factor might be done by passing package `passthru.runtimeDeps` or define list in package and module uses it? Module's `user.packages` list includes those; could have package expose `nvimRuntimeDeps` maybe. Simpler in Nix package call list, and module could refer? Nix module evaluates self.packages.nvim maybe package build includes nvim itself wrapped with config; module shouldn't install wrapper because it wants live checkout. Could factor a Nix file `packages/_nvim-deps.nix` (underscore skipped by mapModules) with function returning deps; both vim.nix and packages/nvim.nix import/call it? But vim.nix has access to `pkgs`; package callPackage also. However `_nvim-deps.nix` using `pkgs` or attr names? Could make function `{pkgs}: [ ... ]`; imported both. That keeps lists in sync. Good plan detail. But package `callPackage` automatically passes dependencies only if in function args; if it imports a file requiring pkgs, could use `pkgs.callPackage ../packages/_nvim-deps.nix {}` but `pkgs` isn't automatically argument? packages receive pkgs? lib/nixos.nix callPackage passes `self = ...` plus extraArgs; default nixpkgs callPackage includes pkgs? Let's inspect lib/nixos.nix around package mapping.

**Tool: shell**

**Input:**
```json
{
  "command": "sed -n '120,220p' lib/nixos.nix; echo ===; grep -n \"callPackage\\|packages =\\|mapModules\" lib/nixos.nix"
}
```

    # a rebuild.
    nixosConfigurations =
      mapAttrs
      (
        hostName: {
          path,
          config,
        }: let
          self' =
            mkMagi
            {
              inherit (host) system;
              lib = import ./. {
                inherit lib;
                pkgs = pkgsFor host.system;
              };
              flake = self;
              hostDir = path;
            }
            // dirsOf (toString self);
          host = config {
            inherit lib;
            self = self';
          };
        in
          nixpkgs.lib.nixosSystem {
            system = host.system;
            specialArgs.self = self';
            modules = mkHostModules {
              inherit host hostName;
              pkgs = pkgsFor host.system;
            };
          }
      )
      hosts;

    # callPackage first: the platform filter reads meta off the built
    # derivation, not off the package function.
    withPkgs = system: extraArgs: packageAttrs: let
      pkgs = pkgsFor system;
    in
      filterAttrs (_: v: !(v ? meta.platforms) || (elem system v.meta.platforms)) (
        mapAttrs (_: v: pkgs.callPackage v ({self = self.packages.${system};} // extraArgs)) packageAttrs
      );

    # Drops empty systems so 'nix flake show' won't show them
    bySystem = fn: filterAttrs (_: v: v != {}) (genAttrs systems fn);

    # treefmt-nix evaluation per system. `treefmt` is a treefmt-nix module
    # (e.g. ./treefmt.nix); the wrapper becomes `nix fmt` and the check
    # makes `nix flake check` fail on unformatted code.
    treefmtEval = system: inputs.treefmt-nix.lib.evalModule (pkgsFor system) treefmt;

    perSystem = {
      apps = bySystem (_: apps);
      # tests need this flake's inputs
      checks = bySystem (
        system:
          (withPkgs system {flake = self;} checks)
          // optionalAttrs (treefmt != null) {
            formatting = (treefmtEval system).config.build.check self;
          }
      );
      devShells = bySystem (system: withPkgs system {} devShells);
      packages = bySystem (system: withPkgs system {} packages);
      formatter =
        if treefmt == null
        then {}
        else bySystem (system: (treefmtEval system).config.build.wrapper);
    };
  in
    (removeAttrs flake [
      "apps"
      "checks"
      "devShells"
      "hosts"
      "modules"
      "packages"
      "systems"
      "treefmt"
    ])
    // {
      inherit nixosConfigurations;
      nixosModules = modules;
    }
    // perSystem;
}
===
156:    # callPackage first: the platform filter reads meta off the built
162:        mapAttrs (_: v: pkgs.callPackage v ({self = self.packages.${system};} // extraArgs)) packageAttrs
184:      packages = bySystem (system: withPkgs system {} packages);


---

## Assistant

_Thinking:_

callPackage can pass pkgs via args if included? Standard callPackage passes all of pkgs attrs matching functionArgs, not `pkgs` itself usually? Actually `pkgs.callPackage fn args` uses `makeOverridable` with autoArgs = pkgs (all attrs) + args; `pkgs` attribute exists inside pkgs? pkgs.pkgs? maybe no; but function can take `pkgs`? Many nixpkgs package functions use `pkgs`? usually not, but can use `callPackage` with `pkgs` var? Actually `pkgs` is in pkgs (pkgs.pkgs maybe self? not sure). Existing packages take individual deps. We can make `_nvim-deps.nix` take individual named args or use `callPackage`? If imported as `import ./_nvim-deps.nix { inherit pkgs; }` simpler with `pkgs` option; module uses `pkgs` and import. But relative path from modules/editors/vim.nix `../../packages/_nvim-deps.nix` and pass pkgs. Fine. Or define list in `lib`? no.

Need include nightly neovim input in package: package file can accept `neovim-nightly`? The flake input not passed automatically to packages except `self` where self.inputs exists? self passed is packages attrset only (`self = self.packages.${system}`), not whole flake. Current package functions only have nixpkgs deps. Could access nightly neovim via `pkgs.neovim`? Input `neovim-nightly` is only in flake closure. To pass to package, modify flake.nix `packages = mapModules ...`? Could use `self.inputs` not in package. Existing flake extraArgs only `self` for checks; packages get `{self = packages}`. Could pass `inputs` or `neovimNightly` via extraArgs for packages in flake.nix, or package can accept `flake`? Maybe add `packages = mapModules ./packages (path: ...?)`. Current `packages = mapModules ./packages import;` mapping to imported fn; withPkgs wrap callPackage extraArgs `{self = self.packages.${system};}`. Could add `inputs = self.inputs` to extraArgs for packages (and checks? checks already flake). That enables packages/nvim.nix function arg `inputs` and use `inputs.neovim-nightly.packages.${pkgs.system}.neovim`. But note `self.inputs` in flake.nix refers original inputs? In `mkFlake` argument pattern `self, nixpkgs ? self.inputs.nixpkgs, ...`? Actually flake.nix calls `mkFlake inputs { ... }`, so self is inputs attrset? Look at outputs: `outputs = inputs: with import ./lib ...; mkFlake inputs { ... }`. mkFlake destructures `{ self, nixpkgs ? ..., ...} @ inputs:` so self = input attrs? Wait lib/nixos.nix `mkFlake = { self, nixpkgs ? self.inputs.nixpkgs, ... }: @ inputs: {...}` Hmm first arg is `inputs` passed from flake outputs, meaning self = inputs (with nixpkgs attr); but inside recursion `self` refers to flake outputs? Let's inspect carefully. `mkFlake = { self, nixpkgs ? self.inputs.nixpkgs, ... }: @ inputs: { ... }` This looks weird: flake.nix uses `inputs` variable (outputs args) passed as self to mkFlake; and `nixpkgs` defaults self.inputs.nixpkgs? Does flake inputs have `.inputs`? Wait in flake.nix, `outputs = inputs:` where `inputs` are flake inputs; `with import ./lib {inherit (inputs.nixpkgs) lib;}; mkFlake inputs {...}`. Then inside mkFlake self is flake inputs? But they use `self.packages`, `self.inputs."neovim-nightly"`, `self.nixosConfigurations`? Search shows `self.inputs."neovim-nightly"` in module where self is flake outputs from mkMagi (`flake` = self from mkFlake? Actually mkMagi sets flake = self where self is mkFlake's first arg? Hmm let's read top of lib/nixos.nix carefully lines 1-180.

**Tool: shell**

**Input:**
```json
{
  "command": "sed -n '1,180p' lib/nixos.nix"
}
```

# lib/nixos.nix --- syntax sugar for flakes
#
# This may look a lot like what flake-parts, flake-utils(-plus), and/or digga
# offer. I reinvent the wheel because (besides flake-utils), they are too
# volatile to depend on. They see subtle and unannounced changes, often. Since I
# rely on this flake as a basis for 100+ systems, VMs, and containers, some of
# whom are mission-critical, I'd rather have a less polished API that I fully
# control than a robust one that I cannot predict, for maximum mobility. It's
# also a more valuable learning experience.
{lib}:
with builtins;
with lib; rec {
  # nixosModulesOf :: attrs -> attrs
  nixosModulesOf = inputs: mapAttrs (_: i: i.nixosModules) (filterAttrs (_: i: i ? nixosModules) inputs);

  mkApp = program: {
    # A bare path fails 'nix flake check'; the app schema wants a string.
    program = toString program;
    type = "app";
  };

  # A flake as one system sees it: packages.${system}.foo -> packages.foo.
  forSystem = system: flake:
    flake
    // mapAttrs (_: v: v.${system} or {}) (
      filterAttrs
      (
        n: _:
          elem n [
            "packages"
            "legacyPackages"
            "devShells"
            "apps"
            "checks"
            "formatter"
          ]
      )
      flake
    );

  # The checkout's layout, rooted at DIR. `self` carries these over the store
  # snapshot; the live checkout's are the config.magi.{dir,*Dir} options in
  # modules/magi.nix, since that's the one a host may want somewhere else.
  dirsOf = dir: {
    inherit dir;
    binDir = "${dir}/bin";
    libDir = "${dir}/lib";
    configDir = "${dir}/config";
    modulesDir = "${dir}/modules";
  };

  # The `self` every module gets
  mkMagi = {
    flake,
    system,
    hostDir,
    lib,
  }:
    forSystem system flake
    // {
      inherit hostDir lib;
      inputs = mapAttrs (_: forSystem system) flake.inputs;
      modules = nixosModulesOf flake.inputs;
    };

  mkHostModules = {
    host,
    hostName,
    pkgs,
    extraModules ? [],
  }:
    [
      {
        nixpkgs.pkgs = pkgs;
        networking.hostName = mkDefault hostName;
      }
      ../.
    ]
    ++ (host.imports or [])
    ++ [
      {modules = host.modules or {};}
      (host.config or {})
      (host.hardware or {})
    ]
    ++ extraModules;

  mkFlake = {
    self,
    nixpkgs ? self.inputs.nixpkgs,
    ...
  } @ inputs: {
    apps ? {},
    checks ? {},
    devShells ? {},
    hosts ? {},
    modules ? {},
    overlays ? {},
    packages ? {},
    systems,
    treefmt ? null,
    ...
  } @ flake: let
    mkPkgs = system:
      import nixpkgs {
        inherit system;
        overlays = attrValues overlays;
        config.allowUnfree = true;
      };

    # One package set per system, not one per host. Instantiating nixpkgs is
    # expensive and every host on a system wants the identical set. The
    # fallback covers a host whose system isn't in 'systems'.
    pkgsBySystem = genAttrs systems mkPkgs;
    pkgsFor = system: pkgsBySystem.${system} or (mkPkgs system);

    # `self.{dir,*Dir}` is the store snapshot nix is evaluating; read files
    # through it (readFile, pathExists, import). `config.magi.{dir,*Dir}` is
    # the live checkout, outside the store, for paths that end up in the built
    # system (links, PATH, sourced rc files) so an edit there doesn't wait for
    # a rebuild.
    nixosConfigurations =
      mapAttrs
      (
        hostName: {
          path,
          config,
        }: let
          self' =
            mkMagi
            {
              inherit (host) system;
              lib = import ./. {
                inherit lib;
                pkgs = pkgsFor host.system;
              };
              flake = self;
              hostDir = path;
            }
            // dirsOf (toString self);
          host = config {
            inherit lib;
            self = self';
          };
        in
          nixpkgs.lib.nixosSystem {
            system = host.system;
            specialArgs.self = self';
            modules = mkHostModules {
              inherit host hostName;
              pkgs = pkgsFor host.system;
            };
          }
      )
      hosts;

    # callPackage first: the platform filter reads meta off the built
    # derivation, not off the package function.
    withPkgs = system: extraArgs: packageAttrs: let
      pkgs = pkgsFor system;
    in
      filterAttrs (_: v: !(v ? meta.platforms) || (elem system v.meta.platforms)) (
        mapAttrs (_: v: pkgs.callPackage v ({self = self.packages.${system};} // extraArgs)) packageAttrs
      );

    # Drops empty systems so 'nix flake show' won't show them
    bySystem = fn: filterAttrs (_: v: v != {}) (genAttrs systems fn);

    # treefmt-nix evaluation per system. `treefmt` is a treefmt-nix module
    # (e.g. ./treefmt.nix); the wrapper becomes `nix fmt` and the check
    # makes `nix flake check` fail on unformatted code.
    treefmtEval = system: inputs.treefmt-nix.lib.evalModule (pkgsFor system) treefmt;

    perSystem = {
      apps = bySystem (_: apps);
      # tests need this flake's inputs
      checks = bySystem (
        system:
          (withPkgs system {flake = self;} checks)
          // optionalAttrs (treefmt != null) {
            formatting = (treefmtEval system).config.build.check self;


---

## Assistant

_Thinking:_

Confusing naming: mkFlake first arg is `self` = inputs? In flake.nix outputs = inputs: mkFlake inputs. So inside mkFlake self.inputs? Wait inputs arg itself has attribute inputs? Flake inputs attrset contains `nixpkgs` etc not `.inputs`. But `self` in mkFlake likely is flake's outputs? Actually flake outputs function first arg `inputs`; but they pass `inputs` and inside `mkFlake { self, nixpkgs ? self.inputs.nixpkgs }` tries `self.inputs.nixpkgs`; does inputs have `.inputs`? In newer Nix flakes, flake outputs receives `inputs` where each input has `.inputs`? Hmm perhaps `inputs.self`? Wait `flake.nix` outputs = inputs: ... mkFlake inputs { ...}. Then inside mkFlake `self` is the first argument = `inputs`. It has attribute `nixpkgs` which is an attrset with `.inputs`? No, inputs.nixpkgs maybe includes `inputs`? Actually flake input attr has `outPath`, `inputs` maybe not self. Yet `self.inputs.nixpkgs` in mkFlake default; perhaps Nix passes flake's own `self`? Wait flake.nix has `outputs = inputs: with import ./lib {inherit (inputs.nixpkgs) lib;}; mkFlake inputs {...}`. `mkFlake` parameter `{ self, nixpkgs ? self.inputs.nixpkgs, ... } @ inputs:`—so self = first arg = flake inputs attrset? Then self.inputs maybe? Hmm maybe `inputs` includes a `self` attribute automatically referencing flake outputs? No, `outputs = inputs: ...` inputs has `.self` maybe yes! In Nix flakes, inputs attrset has `self` field? I think `inputs.self` is available? Actually flake outputs function receives `inputs` attrset, where `inputs.self` is the flake itself? I recall `outputs = { self, nixpkgs, ... }: ...` destructuring gets `self` = original flake, indeed Nix passes `self` as an input! Yes flake.nix does `outputs = inputs:` so `inputs.self` is flake outputs object. And mkFlake `{ self, nixpkgs ? self.inputs.nixpkgs, ... }` destructures `self` = flake's self, so `self.inputs` = flake inputs. And `nixpkgs` defaults self.inputs.nixpkgs. That makes sense. `mkFlake` receives full flake inputs attrset including `self` key via `mkFlake inputs {...}`; destructures self. Then packages extraArgs `self = self.packages.${system}` overrides packages self, not flake. To access flake inputs from package, need pass e.g. `inputs = self.inputs` in package extraArgs, or specifically `neovim-nightly = self.inputs.neovim-nightly.packages.${system}.neovim`? Could add in flake.nix packages call or withPkgs. Existing module accesses `self.inputs."neovim-nightly".packages.neovim` because mkMagi `flake = self` and forSystem includes all? Wait mkMagi `inputs = mapAttrs (_: forSystem system) flake.inputs;` where flake = self = flake outputs? Hmm self in mkFlake is flake core? No matter.

We can plan modify `flake.nix` packages line or `lib/nixos.nix` extraArgs to pass input neovim. Maybe package `nvim.nix` accept `inputs` from flake extraArgs? Simpler in flake.nix:
```
packages = mapModules ./packages import;
```
could define `packages.nvim`? In flake.nix `packages = (mapModules ./packages import) // { nvim = pkgs? }` not have pkgs per system; mapModules returns functions per system. Could add `neovim-nightly` in extraArgs from mkFlake? Change withPkgs extra args for packages to include `inputs = self.inputs;` or maybe `neovim-nightly = self.inputs."neovim-nightly";`. In flake.nix call:
```
packages = mapModules ./packages import;
```
and in `mkFlake` `withPkgs = system: extraArgs:` ; for packages extraArgs could be `{inputs = self.inputs;}`. But checks passes flake self. Could instead package file accept `neovim-nightly` and flake.nix uses `packages = mapModules ./packages (p: import p { inherit ...?})` no, import returns function; callPackage can pass a flake input derivation argument e.g. in `perSystem` packages line:
```
packages = bySystem (system:
  let pkgs = pkgsFor system; in
  (withPkgs system {} packages)
  // { nvim = pkgs.callPackage ./packages/nvim.nix {
         neovim = self.inputs."neovim-nightly".packages.${system}.neovim;
       };
  });
```
But if packages/nvim.nix is also in mapModules, duplicate conflict; could call it `packages/nvim.nix` and override same attr with custom call? mapModules yields nvim; override with callPackage passing extra arg. Or modify `withPkgs` calls to accept package-specific? Better simplest: in `flake.nix`, create packages attrset manually merging `mapModules ./packages import // { nvim = ... }`? But needs pkgs per system, mkFlake handles. Could add extraArgs for packages globally: maybe in `lib/nixos.nix`:
```
packages = bySystem (system: withPkgs system {inputs = self.inputs;} packages);
```
Wait `self` inside mkFlake is flake self (with inputs), yes in perSystem closure `self` available? `inputs` maybe flake inputs; `self.inputs` used in `nixpkgs` default. So pass `inputs = self.inputs` or `flake = self` to packages too. But names: package fn arg `inputs` or `neovim-nightly`? Could pass `neovimNightly = self.inputs."neovim-nightly".packages.${system}.neovim;` to all packages harmless. Or package can accept `neovim-nightly` via extraArg `inputs = self.inputs`. Need plan mention wiring nightly neovim input into package.

Maybe simpler package uses `pkgs.neovim-unwrapped` not nightly? But config targets 0.13+ and `vim._core.ui2` / vim.pack requires nightly; nixpkgs nixos-unstable now maybe 0.13? Date Dec 2026, nixpkgs unstable might be 0.13? But module explicitly takes input nightly for 0.13+; should reuse same input. So wire input.

Tests: repo has NixOS checks in test/nixos/modules/editors-vim.nix. New package should get tests likely `test/nixos/packages/`? Let's inspect test/nixos structure to see package tests pattern.

**Tool: shell**

**Input:**
```json
{
  "command": "find test/nixos -maxdepth 3 -type f | sort; echo ===; cat test/nixos/default.nix; echo ===; ls test/nixos/packages 2>/dev/null; grep -rn \"self.packages\\|packages\\.\" test/nixos | head -80"
}
```

test/nixos/default.nix
test/nixos/hosts.nix
test/nixos/installer.nix
test/nixos/lib/modules.d/alpha.nix
test/nixos/lib/modules.d/default.nix
test/nixos/lib/modules.d/_hidden.nix
test/nixos/lib/modules.d/notes.txt
test/nixos/lib/modules.d/README
test/nixos/lib/modules.nix
test/nixos/_lib.nix
test/nixos/lib/pkgs.nix
test/nixos/modules/agenix.nix
test/nixos/modules/battery.nix
test/nixos/modules/bluetooth.nix
test/nixos/modules/dev.nix
test/nixos/modules/editors-vim.nix
test/nixos/modules/fingerprint.nix
test/nixos/modules/flatpak.nix
test/nixos/modules/fs.nix
test/nixos/modules/games/emulators.nix
test/nixos/modules/home.nix
test/nixos/modules/magi.nix
test/nixos/modules/profiles.nix
test/nixos/modules/wifi.nix
test/nixos/modules/wm/i3.nix
test/nixos/modules/wm.nix
test/nixos/modules/wm/plymouth.nix
test/nixos/modules/wm/theme.nix
test/nixos/modules/xdg.nix
test/nixos/root.nix
===
# test/nixos/default.nix --- entry point for checks.<system>.nixos
#
# flake.nix already wires 'checks = mapModules ./test import', and mapModules
# picks up any directory holding a default.nix, so this file is the whole
# hookup.
#
# mapModules is only one level deep, so every suite under test/nixos/ is joined
# into this one derivation. They are also hung off passthru, which keeps
# individual suites addressable while iterating:
#
#   nix build --no-link .#checks.x86_64-linux.nixos
#   nix build --no-link .#checks.x86_64-linux.nixos.passthru.lib-modules
#
# 'flake' comes from the extra callPackage argument that lib/nixos.nix hands to
# checks; the suites need this flake's own inputs to evaluate our modules.
{
  lib,
  pkgs,
  symlinkJoin,
  flake,
  ...
}: let
  testLib = import ./_lib.nix {inherit lib pkgs flake;};

  suites = lib.mapAttrs (name: path: testLib.mkSuite name (import path testLib)) (
    testLib.collectSuites ./.
  );
in
  symlinkJoin {
    name = "nixos-tests";
    paths = lib.attrValues suites;
    passthru = suites;
    # Every host in hosts/ is x86_64, and the meta.platforms filter in
    # lib/nixos.nix means aarch64 simply gets no 'nixos' check.
    meta.platforms = ["x86_64-linux"];
  }
===
test/nixos/modules/editors-vim.nix:154:    expr = elem flake.inputs."neovim-nightly".packages.${system}.neovim on.user.packages;


**Tool: shell**

**Input:**
```json
{
  "command": "cat test/nixos/modules/packages.nix 2>/dev/null || true; for f in test/nixos/*.nix test/nixos/*/*.nix; do echo ===$f; head -60 \"$f\"; done | head -300"
}
```

===test/nixos/default.nix
# test/nixos/default.nix --- entry point for checks.<system>.nixos
#
# flake.nix already wires 'checks = mapModules ./test import', and mapModules
# picks up any directory holding a default.nix, so this file is the whole
# hookup.
#
# mapModules is only one level deep, so every suite under test/nixos/ is joined
# into this one derivation. They are also hung off passthru, which keeps
# individual suites addressable while iterating:
#
#   nix build --no-link .#checks.x86_64-linux.nixos
#   nix build --no-link .#checks.x86_64-linux.nixos.passthru.lib-modules
#
# 'flake' comes from the extra callPackage argument that lib/nixos.nix hands to
# checks; the suites need this flake's own inputs to evaluate our modules.
{
  lib,
  pkgs,
  symlinkJoin,
  flake,
  ...
}: let
  testLib = import ./_lib.nix {inherit lib pkgs flake;};

  suites = lib.mapAttrs (name: path: testLib.mkSuite name (import path testLib)) (
    testLib.collectSuites ./.
  );
in
  symlinkJoin {
    name = "nixos-tests";
    paths = lib.attrValues suites;
    passthru = suites;
    # Every host in hosts/ is x86_64, and the meta.platforms filter in
    # lib/nixos.nix means aarch64 simply gets no 'nixos' check.
    meta.platforms = ["x86_64-linux"];
  }
===test/nixos/hosts.nix
# test/nixos/hosts.nix --- tests for hosts/
#
# Every live host in hosts/ is applied and evaluated here: evalHost fabricates
# the `self` argument and routes the host through the same mkHostModules that
# mkFlake uses.
#
# One test, on purpose. Forcing system.build.toplevel down to its derivation
# path drags the whole configuration through evaluation -- assertions, type
# checks, unbound variables and all -- without building anything, and that is
# the check that catches real breakage. Everything else about a host is either
# visible the moment it boots or a deliberate choice this file shouldn't be
# re-litigating.
{
  presets,
  lib,
  ...
}:
with lib; let
  # Hosts that cannot be evaluated right now, quarantined rather than guessed
  # at when the fix needs a hardware decision the test suite cannot make.
  broken = [];

  buildable = removeAttrs presets.hosts broken;
in {
  testEveryHostEvaluates = {
    expr = mapAttrs (_: c: isString c.system.build.toplevel.drvPath) buildable;
    expected = mapAttrs (_: _: true) buildable;
  };
}
===test/nixos/installer.nix
# test/nixos/installer.nix --- tests for installer/ and install.zsh's inputs
#
# The installer scaffolds new hosts out of installer/host-template.nix onto
# installer/disko-single.nix. Both are plain data/functions, so pin them here:
# the layout's shape, the template's wiring, and a full evaluation of a
# scaffolded host (the closest `magi test nixos` gets to a trial install).
{
  lib,
  evalSystem',
  mkMagi,
  ...
}:
with lib; let
  self = mkMagi {};
  layout = import ../../installer/disko-single.nix {
    device = "/dev/vda";
    swapSize = "8G";
  };
  partitions = layout.disko.devices.disk.main.content.partitions;

  apply = args: import ../../installer/host-template.nix ({inherit lib self;} // args);

  baseArgs = {
    hostName = "testbox";
    user = "gerson";
    role = "workstation";
    desktop = "i3";
    networks = ["ca"];
    hardware = [
      "cpu/amd"
      "ssd"
    ];
    diskoConfig = {};
    hardwareConfig = {};
    userPasswordHash = "user-hash";
    rootPasswordHash = "root-hash";
  };
  host = apply baseArgs;

  evaluated = evalSystem' {
    hostName = "testbox";
    inherit host;
    extraModules = [{disko.devices = layout.disko.devices;}];
  };
in {
  testDiskoTargetsDevice = {
    expr = layout.disko.devices.disk.main.device;
    expected = "/dev/vda";
  };

  testDiskoEsp = {
    expr = with partitions.ESP; {
      inherit size;
      type = content.type;
      mountpoint = content.mountpoint;
    };
    expected = {
      size = "1G";
      type = "filesystem";
      mountpoint = "/boot";
===test/nixos/_lib.nix
# test/nixos/_lib.nix --- the guts of the nixos test suite
#
# NOTE: The '_' prefix keeps this file out of collectSuites' sweep.
#
# Every suite under test/nixos/ is a function taking this attrset and returning
# an attrset in nixpkgs' lib.runTests shape:
#
#   { evalConfig, ... }: {
#     testI3StartsX11 = {
#       expr = (evalConfig [{ modules.wm.desktop = "i3"; }]).services.xserver.enable;
#       expected = true;
#     };
#   }
#
# This harness fabricates the 'self' specialArg itself (with the real mkMagi, so
# it can't drift) instead of building flake.nixosConfigurations, so a suite
# can point a module at a fixture tree rather than at /etc/magi.
{
  lib,
  pkgs,
  flake,
}:
with builtins;
with lib; let
  dir = toString ../..;
  system = pkgs.stdenv.hostPlatform.system;
in rec {
  inherit
    lib
    pkgs
    flake
    dir
    system
    ;

  # Built with the check's own pkgs so the library under test has the same
  # package set the modules get (mkWrapper and friends throw without one),
  # just as mkFlake does per host.
  magiLib = import ../../lib {inherit lib pkgs;};

  # Every host in hosts/, unevaluated: { <name> = { path, config }; }
  hosts = magiLib.mapHosts ../../hosts;

  # A stand-in for the 'self' specialArg mkFlake assembles.
  #
  # DIR stands in for the store snapshot. Point it at a fixture tree to feed a
  # module config/ files the live ones would otherwise decide for it. What a
  # module *links* to is config.magi.dir, an option, and stays /etc/magi
  # here as on any host; a suite that wants links to follow the fixture sets it
  # (and gets the store-path assertion it deserves, should it force one).
  mkMagi = {
    dir ? toString ../..,
    hostDir ? dir,
  }:
    magiLib.mkMagi
    {
      inherit flake system hostDir;
      lib = magiLib;
    }
    // magiLib.dirsOf dir;
===test/nixos/root.nix
# test/nixos/root.nix --- tests for ./default.nix, the root module
#
# default.nix imports all of modules/, declares the `user` alias, and sets the
# universal defaults every host inherits. Only the alias is tested: the
# defaults are one-liners whose absence is obvious on first use. The naming
# breaks the mirror convention used elsewhere under test/nixos/ only because
# default.nix is taken here: this directory's default.nix is the check entry
# point.
{
  evalConfig,
  presets,
  lib,
  ...
}:
with lib; {
  testUserIsAliasedToUsersUsers = {
    expr = let
      u = presets.bare.users.users.test;
    in {
      inherit (u) home isNormalUser;
    };
    expected = {
      home = "/home/test";
      isNormalUser = true;
    };
  };

  # `user` borrows users.users' own element type, so lists merge instead of
  # clobbering. This used to be types.attrs, whose shallow // meant that of the
  # nine modules contributing to user.extraGroups only the last survived when
  # read back off config.user. Both views must agree, and both must hold every
  # contributor.
  testConfigUserAggregatesLists = {
    expr = let
      c = evalConfig [
        {
          modules.profiles.hardware = ["audio" "scanner"];
        }
      ];
      groups = sort lessThan c.user.extraGroups;
    in {
      agree = groups == sort lessThan c.users.users.test.extraGroups;
      merged = all (g: elem g groups) [
        "audio"
        "scanner"
        "wheel"
      ];
    };
    expected = {
      agree = true;
      merged = true;
    };
  };
}
===test/nixos/lib/modules.nix
# test/nixos/lib/modules.nix --- tests for lib/modules.nix
#
# These are the walkers the whole flake is built on: default.nix loads all of
# modules/ through mapModulesRec', flake.nix builds hosts through mapHosts, and
# lib/default.nix loads itself through mapModules. A broken walker takes every
# host eval down with it, so only the rules that fail *quietly* are pinned
# here, against the fixture tree in modules.d/ (see its README).
{
  lib,
  magiLib,
  ...
}:
with lib; let
  inherit (magiLib) mapModules mapModulesRec' modulePaths;
  fixtures = ./modules.d;
in {
  # A .nix file is taken by its basename; a directory only if it holds a
  # default.nix. default.nix itself, '_'-prefixed names and non-.nix files are
  # all skipped -- and a skipped module is just a module that never loads.
  testMapModulesSkipRules = {
    expr = mapModules fixtures import;
    expected = {
      alpha = "alpha";
      beta = "beta";
    };
  };

  # mapModulesRec' flattens the tree, descends into directories without a
  # default.nix (gamma), and takes a default.nix-bearing directory as the
  # directory itself (beta).
  testMapModulesRecPrimeFlattensTheTree = {
    expr = mapModulesRec' fixtures baseNameOf;
    expected = [
      "alpha.nix"
      "beta"
      "inner.nix"
    ];
  };

  # Every path comes back rooted in the tree it was read out of. This is the
  # regression guard for interpolating DIR as a path instead of stringifying it:
  # doing so copies the tree into the store, and every path below the top level
  # then points into that copy rather than at the real source.
  testMapModulesRecPrimeDoesNotCopyToTheStore = {
    expr = all (hasPrefix "${toString fixtures}/") (modulePaths fixtures);
    expected = true;
  };
}
===test/nixos/lib/pkgs.nix
# test/nixos/lib/pkgs.nix --- tests for lib/pkgs.nix
#
# Both helpers return derivations, so the suite asserts on the names they
# compute rather than on anything built. That is where the bugs have lived:
# mkWrapper used to interpolate its package, which stringified the derivation
# to its store path and named the result after a mangled one, and


---

## Assistant

_Thinking:_

Test/nixos suites don't currently access packages? evalConfig via mkMagi gives self.packages maybe. Could add package test under test/nixos/modules/editors-vim.nix or packages/nvim.nix? The test suite collects nested dirs? collectSuites recurses probably. Not necessary but plan should include checks of wrapper shape/eval maybe.

Need decide whether to plan for plugin prefetching. Let's evaluate feasibility and likely user expectation. "Wrap @config/nvim/ in a way I can run it from any setup using 'nix run' or 'nix shell'." They may want to try their config on another machine quickly: `nix run github:gersonfaneto/Magi#nvim` gets their config & neovim and maybe plugins auto-install. If we pre-bundle config only, first run requires network and clones 49 plugins, builds cargo/npm etc. That's still "works" but not fully reproducible. "Wrap" usually in Nix packaging means make a package out of config directory, maybe with all plugin dependencies fetched and installed. Could be they'd expect `nix run` to start working offline/without prompts. We should present options in plan and ask. But maybe we can design prefetched plugins in a clean way.

Let's think if we can fetch configured plugins via Nix without building them in sandbox, yet let vim.pack manage builds on first launch. Maybe package includes a plugin source cache? vim.pack clones from GitHub URL; could rewrite specs? Not ideal. Could seed user's plugin dir with plugin sources from store (copy on first run) and also trigger builds for build specs? See vim.pack build event: Config `utils.pack.add` creates autocmd `PackChanged` only after specs registered. If plugin dirs pre-copied on wrapper first launch before starting nvim, lockfile maybe writable copy; vim.pack.add sees installed plugins (lock entries) and does not trigger PackChanged install, so build functions don't run. But could wrapper also run a build script? Not trivial for plugin functions (Lua build functions rely on nvim). Could add to config `M.add` to call build for installed but not built? There is built marker tracking in `stdpath state/built_<name>`; build() called only from PackChanged callback. Could adjust config or wrapper generate state markers? Actually if build not done, blink falls back to lua fuzzy (graceful), LuaSnip maybe without jsregexp works? markdown-preview app npm install missing => command may fail; treesitter parser install needed via TSInstall anyway; molten etc maybe. So plugins sources pre-fetched, builds happen? We could modify config/nvim/lua/minimal/utils/pack.lua to call `M.build(spec, path)` for existing plugins once at startup if state marker missing? That would run build commands on user machine with toolchains, network if npm install; and existing semantic maybe improvement: currently plugin builds happen only on PackChanged; preinstalled from Nix would need build. But adding build trigger for all installed plugins at startup could spawn cargo/npm etc loudly? Build checks built marker based on inode; fresh copy from store gets new inode, so would build. Could be okay but big change.

Alternative package prefetch just *.git* repos into an offline mirror and configure git `url."file://..."`? Overkill.

Alternative package uses `vim.pack` online as designed and simply wraps config + deps. Most aligned with repo's existing architecture and no config changes except maybe wrapper. Could mention "plugins still install via vim.pack on first launch (into isolated data dir), same as on Magi; we don't vendor them because several build from source with network (cargo/npm)" and offer as future improvement. That seems reasonable plan. But could prefetch plugin repos only? Not necessary unless user asks offline. We should ask clarifying question on plugins/deps? The plan conversation should ask. We can ask via question tool maybe choices:
1. Plugin strategy: let vim.pack install on first launch (recommended, matches current Magi setup, includes toolchains); or pre-vendor locked plugins as Nix fixed-output derivations (fully offline, heavier/complex builds). Actually can we pre-vendor without building? If we choose pre-vendoring, we'd need handle builds and update. Might specify "vendor plugin sources pinned by lockfile and build them at package build time" requires network deps; Nix fetchgit can fetch from GitHub pinned rev, cargo vendor maybe `cargoDeps` via importCargoLock needs fetch? Could fetch cargo vendor via fixed-output? complicated. So recommend online vim.pack.

2. Scope of deps: full same set as modules/editors/vim.nix (recommended) vs minimal core.
3. Isolation: separate NVIM_APPNAME/data dir vs default nvim? Probably separate nested config `nvim-magi` recommended.

But maybe don't overburden user; ask a concise question after presenting findings/plan. User is in plan mode; need discuss plan directly. Could produce a plan and ask key decision. We should inspect `config/nvim` tests etc for any impact if modifying config pack path; if wrapper uses symlinked config dir under user's XDG config with appname, no config changes at all! Let's verify that approach carefully:
- Package output `$out/share/nvim-config` symlink/copy of config tree from store (`../config/nvim` becomes store path because flake source).
- Wrapper script `nvim`:
  - `app="${NVIM_APPNAME:-nvim-magi}"`? Wait if user sets NVIM_APPNAME intentionally perhaps should honor? For standalone package, maybe fixed appname `nvim-magi` or allow override? If allow override, config paths change. Fixed `NVIM_APPNAME=nvim-magi` maybe. Could use a distinct appname like `magi-nvim`; standard convention `nvim-magi`.
  - Determine config root `${XDG_CONFIG_HOME:-$HOME/.config}/nvim-magi`.
  - Create dir; symlink top-level entries from package config into it except `nvim-pack-lock.json` which is copied if absent (writable). Need also ensure if package config update adds/removes files, links refreshed; remove dangling? Could script `find` clean only symlinks perhaps. Simpler `ln -sfn` for each entry in store config; for lockfile, if absent `cp`; perhaps every launch overwrite symlinks; old removed entries could remain but okay or clean with marker. Need preserve? No user edits in wrapper config dir ideally. Could instead copy all config on first run and update if package version changed; but symlink avoids stale code. Also `init.lua` symlink read-only, lockfile real copy.
  - `export NVIM_APPNAME=nvim-magi` then `exec ${neovimNightly}/bin/nvim "$@"`, with PATH prepended to deps (e.g. `export PATH=${lib.makeBinPath deps}:$PATH`) or use writeShellApplication runtimeInputs. If using makeWrapper: `wrapProgram ${neovim}/bin/nvim --prefix PATH : ... --set NVIM_APPNAME nvim-magi`; plus setup script needed to create symlink forest/lockfile before exec; could wrap nvim in shell script.
  - But when wrapper runs, it creates config links each time. If run inside `nix shell`, works. If `nix run .#nvim --`, works.
  - `NVIM_APPNAME=nvim-magi` means `stdpath('config')` = `~/.config/nvim-magi`, `stdpath('data')` = `~/.local/share/nvim-magi`, state/cache isolated; good.
  - If XDG_CONFIG_HOME set custom, follow it. Home-manager on Magi sets configLink nvim (normal appname) unaffected.
  - Lockfile read from writable copy in `~/.config/nvim-magi/nvim-pack-lock.json`, so vim.pack works fully (updates and writes). If package lock changes after flake update, existing copy won't update automatically. Could handle: the wrapper could compare store lock to a marker? If user hasn't updated plugins manually, might want new lock. Could copy store lock each launch overwriting; but then `:packupdate` and lock changes lost each launch, though plugin disk state remains and vim.pack sees lock rev old vs disk? On next launch lock overwritten old rev; lock_sync doesn't compare disk rev if installed; no reinstall; updates still show? Not ideal. Better seed once; document `:packupdate` or delete config dir to refresh. Or use package version marker in state e.g. `$data/.nix-lock-rev`; when package lock changes, update config lock only if user's lock unchanged from previous seeded lock; if user changed it, preserve. Nice but maybe extra. Plan can mention seed lock once; flake update with new lock could be detected and reseeded if untouched; maybe not needed.

Wait config package symlink forest under user config writes lockfile, but vim.pack uses `stdpath('config')/nvim-pack-lock.json`; fine. Plugins installed into `$XDG_DATA_HOME/nvim-magi/site/pack/core/opt`. Build toolchains PATH includes cargo etc. But can plugin builds find `nvim` executable? PATH includes wrapper's nvim? Wrapper script path is in `$PATH` by nix shell/run? With `writeShellApplication` runtimeInputs prepends deps including neovim package. Build commands use `sh`, `make`, etc. Fine.

Potential conflict: `config/nvim/tests/minimal_init.lua` uses stdpath data plenary; tests via Makefile in package config not used.

Need inspect `modules/editors/vim.nix` dependency list to share. What about `qt6.qtdeclarative` and `QML_IMPORT_PATH` env (used by qmlls). Current module sets environment.sessionVariables QML_IMPORT_PATH globally. Wrapper should set QML_IMPORT_PATH to `${pkgs.qt6.qtdeclarative}/lib/qt-6/qml` too. Also `NVIM_NF` opt-in? Package wrapper maybe should not set unless user env; they can `NVIM_NF=1 nix run ...`? If wrapper uses `writeShellApplication` runtime env preserves user env. Could expose package variant or env variable; simply honor existing `NVIM_NF` env. `DOTFILES_HOME` optional. Also `XDG_*` defaults? Config requires? Earlier AGENTS says magi aborts if XDG_BIN_HOME etc unset, not nvim. Nvim itself no.

What about clipboard provider: module comments says stock pkgs.neovim wrapper supplies clipboard provider; unwrapped nightly needs `xclip` on PATH. Package deps include xclip so wrapper prepends PATH, good. Could also include `wl-clipboard`? Existing list only xclip; keep same.

What about `git` needed by vim.pack; included.

Could package expose `passthru.config` or `unwrapped`? Maybe not essential. Could name attr `nvim-magi` vs `nvim`. Let's consider `nix shell .#nvim` if package attr `nvim` works. If wrapper binary named `nvim`, `nix shell .#nvim` puts it in PATH ahead of system nvim? `nix shell` builds shell with bin; yes. `nix run .#nvim` runs. Good. Maybe package named `nvim-magi` also binary `nvim-magi`? User may want `nvim`? Wording "run it from any setup using nix run or nix shell" likely expects `nix run .#nvim` maybe; we can choose `nvim` and mention. But potential confusion with package `nvim` in flake; no existing. Could use `neovim`? Nixpkgs package is neovim. I think `nvim` is natural and binary `nvim`. Ask user? Maybe plan state `packages.<system>.nvim` with `bin/nvim`, alias maybe `nvim-magi`? Wait isolation appname doesn't require binary name. Could expose `nvim` only. `nix shell github:.../Magi#nvim` from any directory works because flake root; `nix run github:.../Magi#nvim -- file` also.

But if from any setup without cloning, flake reference `nix run github:gersonfaneto/Magi#nvim` would fetch flake; fine. Package needs flake source include config/nvim; ../config/nvim path inside flake store. Good.

Need maybe add a test in test/nixos for package wrapper? Could add `test/nixos/packages.nix` or extend editors-vim test. Existing tests only NixOS; package tests could be evaluation only? Tests are lib.runTests expr comparisons; can inspect derivation meta/name/buildCommand? Could assert package attr exists, `bin/nvim` wrapper script contains expected env lines, config tree in output? Derivation output not built during eval? In lib.runTests expr can use `builtins.pathExists`? Only eval; can inspect `pkg.drvPath` or `pkg.name`, meta. Or use `pkgs.runCommand`? Checks build derivations? `mkSuite` maybe check derivation? Let's inspect _lib mkSuite; but likely tests evaluate. Could add test ensuring packages.nvim has mainProgram nvim and wrapper includes dependency list? To inspect wrapper script, need derivation build; test could use `pkg.overrideAttrs`? Not necessary; maybe add a `passthru` test? Plan mention add NixOS suite assertions for package wiring and shared deps; and run `magi test nixos` + `nix fmt`.

But maybe user only wants plan, not implementation; we should present plan and ask decision. In plan mode, we should not write files. Need answer with proposed approach and key choices. Could ask question tool with options. Let's formulate key decision: plugin handling and deps/isolation maybe one question with multiple? question tool supports questions array. Ask:
- Should wrapper pre-vendor pinned plugins from `nvim-pack-lock.json` (offline-ready, but build steps still may need network/toolchains or complex Nix build) or keep vim.pack's normal first-run install (recommended)? Hmm "pre-vendor" might be misleading. Maybe options:
  1. Online vim.pack (recommended): package ships config + nvim + toolchains; plugins install/build on first launch into isolated appname dir, matching Magi behavior.
  2. Fully pinned/offline: fetch each locked plugin at Nix build time, prebuild where possible (blink/LuaSnip/markdown-preview etc.), no first-run clone/build. More work and maintenance; some plugins may still need network/toolchains.
- Which tools: full current module list vs minimal (core + plugin builds, LSPs resolved from host PATH). Recommended full? Maybe "from any setup" full. Could ask.
- Package/name: `nvim` vs `nvim-magi`; separate appname/data. Maybe just state plan assuming `nvim` and separate `nvim-magi`; ask only if needed. Better ask up to 2 questions to avoid too many.

Let's consider whether maybe "wrap config/nvim" means use `wrapNeovimUnstable`? Could mention Nix wrapper approach but explain why custom wrapper: config discovers specs via `stdpath('config')`, so need full tree on config path and avoid VIMINIT/wrapNeovim. We can state.

Need ensure plan includes exact files:
- `packages/nvim.nix` (or `_nvim-deps.nix` helper) package attr `nvim`: take `neovimNightly` passed from flake? Need plan concrete routing:
  - `lib/nixos.nix` or flake.nix pass nightly input somehow. Maybe simplest package file accepts `neovimNightly` and wire in flake.nix by custom package mapping? Let's design exact minimal flake change:
    Current `flake.nix`:
    ```
    packages = mapModules ./packages import;
    ```
    In `lib/nixos.nix` `withPkgs` extra args only self for checks. Could add `neovim-nightly` to package call? We don't want modify lib/nixos.nix broadly; could define package file name maybe `nvim.nix` that receives `flake`? packages currently not passed flake. We can modify `lib/nixos.nix` packages line:
    ```
    packages = bySystem (system: withPkgs system {inputs = self.inputs;} packages);
    ```
    Then packages/nvim.nix takes `inputs` and uses `inputs."neovim-nightly".packages.${pkgs.stdenv.hostPlatform.system}.neovim`. Is `self.inputs` accessible in `mkFlake`? yes `nixpkgs ? self.inputs.nixpkgs`. But package derivation also gets `pkgs` call? The function args include `inputs` auto arg if provided; `pkgs`? `pkgs.callPackage` autoArgs includes `pkgs`? Actually in package function can declare `lib, stdenv, ...` and access system via `stdenv.hostPlatform.system`; to get input maybe pass `neovim = self.inputs."neovim-nightly".packages.${system}.neovim` directly. Change packages line to:
    ```
    packages = bySystem (system: withPkgs system {neovimNightly = self.inputs."neovim-nightly".packages.${system}.neovim;} packages);
    ```
    But all packages receive extra arg ignored except nvim. Or maybe `inputs = self.inputs;` cleaner. Need note `self` in perSystem refers flake self? In `mkFlake`, function arg `self` is flake outputs? Wait earlier confusion: `outputs = inputs: ... mkFlake inputs` passes inputs attrset to mkFlake; mkFlake destructures `{ self, nixpkgs ? self.inputs.nixpkgs, ... } @ inputs:`. The argument attrset `inputs` includes a `self` key because Nix makes `inputs.self` available; yes. So in flake.nix, `self` variable is flake outputs? Actually Nix passes outputs args with `self` attribute = final flake outputs? Yes. So self.inputs = flake inputs. Good. So package module can get `self.inputs.neo...`.

    Wait `withPkgs` has parameter `packageAttrs` and uses `self.packages.${system}` inside, where `self` is the mkFlake arg (flake self outputs? self.packages maybe final? yes recursion works).
    We can pass `neovimNightly = self.inputs."neovim-nightly".packages.${system}.neovim;` in packages extraArgs. Or change packages invocation in flake:
    ```
    packages = mapModules ./packages import;
    ```
    mkFlake line modified. Tests may pin? No.
    Also package can use `neovimNightly` attr. Good.

  - Shared deps: create `packages/_nvim-deps.nix` (underscore skipped by mapModules) exporting function taking `pkgs` maybe:
    ```
    {pkgs}: let inherit (pkgs) ...; in [ ... ]
    ```
    But package function callPackage can `let deps = import ./_nvim-deps.nix { inherit pkgs; };` need `pkgs` arg; can accept `pkgs` from callPackage? Standard callPackage does pass `pkgs` if `pkgs.pkgs`? Let's check quickly with nix eval? Maybe not needed in plan; can take explicit individual deps? Or make `_nvim-deps.nix` take `lib`? Actually Nixpkgs `callPackage` autoArgs is `pkgs`, it looks up function args in `pkgs` attrset. Is there an attribute `pkgs` in `pkgs`? I think `pkgs.pkgs` maybe not; let's test with nix repl? Could use `nix eval --expr '(import <nixpkgs> {}).pkgs ? pkgs'` maybe. Not needed; use module `modules/editors/vim.nix` importing `_nvim-deps.nix { inherit pkgs; }`; package function can simply avoid pkgs by using `import ./_nvim-deps.nix {inherit pkgs;}` but needs pkgs arg; could instead `_nvim-deps.nix` be a function `{ lib, ... }:` taking explicit packages? Or define `packages/_nvim-deps.nix` as function taking `pkgs` and in package use `pkgs.callPackage ./_nvim-deps.nix {}`? Hmm could pass `pkgs` into callPackage args:
    `packages = mapModules ./packages (path: ...)` no. Actually define `_nvim-deps.nix` with `{ pkgs }: [ ... ]` and in package file include `pkgs` in args: check if callPackage passes pkgs? Let's check quickly shell.

**Tool: shell**

**Input:**
```json
{
  "command": "nix eval --raw --expr 'let pkgs = import <nixpkgs> {}; in if pkgs ? pkgs then \"yes\" else \"no\"' 2>&1 | head -5"
}
```

/bin/bash: line 1: nix: command not found


---

## Assistant

_Thinking:_

No nix in shell? Maybe dev shell not active. We can avoid. Standard nixpkgs callPackage has `pkgs` as argument? I think yes: package `pkgs.callPackage` passes `pkgs`? Actually nixpkgs package functions rarely take `pkgs`, but `callPackageWith` autoArgs = pkgs // extra; the attrset pkgs usually has `pkgs` alias? In nixpkgs `pkgs/top-level/default.nix` maybe `pkgs = ...;` includes `pkgs` via `self`? I recall `pkgs.pkgs` exists? Not sure. Could make helper not depend on pkgs.bind `pkgs` argument by using `{ lib, ... }`? No list needs packages. Could pass to helper as explicit function in module and package:
```
# packages/_nvim-deps.nix
{ pkgs }: with pkgs; [ ... ]
```
In module: `deps = import ../../packages/_nvim-deps.nix { inherit pkgs; };`
In package: accept `pkgs`? Could instead accept all packages via `callPackage` and build list from named args there, while module imports helper? To avoid duplication either package imports module? Maybe use a Nix file with explicit package attr names resolved against passed set:
```
# packages/_nvim-deps.nix
{ pkgs }:
with pkgs;
[
  editorconfig-core-c
  ...
]
```
For package, we can call `import ./_nvim-deps.nix { inherit pkgs; }` only if `pkgs` arg is available. Check `pkgs.callPackage` does pass `pkgs`? Let's recall nixpkgs `callPackageWith = autoArgs: fn: args: ... let f = if builtins.isFunction fn then fn else import fn; auto = builtins.intersectAttrs (builtins.functionArgs f) autoArgs; in f (auto // args);` and callPackage = callPackageWith pkgs; `pkgs` attrset from stdenv? In nixpkgs `pkgs` is `self` and likely has `pkgs`? empirically many packages do `{ pkgs, ... }:` in nixpkgs? Yes I've seen nixpkgs packages with `pkgs` argument? Not common but `pkgs` is passed? Actually `pkgs/stdenv/generic/make-derivation.nix`? Hmm I think `pkgs` attrset has `lib`, `stdenv`, but not self-reference `pkgs`? `pkgs/top-level/default.nix` returns `pkgs` with `pkgs = self;` maybe yes. Could avoid risk by in package use `import ./_nvim-deps.nix { pkgs = pkgs; }` with package function arg `pkgs` and ensure flake passes it? Existing packages don't use `pkgs` arg because all auto. We can just define helper signature `{ pkgs }` and in package file take `pkgs` maybe works. Or helper takes packages function: `{ inherit (pkgs) ... }` no.

Alternative define deps list in module and package import module? Not good.

Could make helper a function taking package names list? `_nvim-deps.nix` could be a Nix expression `pkgs: [ ... ]`; module uses `import ../../packages/_nvim-deps.nix pkgs`; package could use `import ./_nvim-deps.nix pkgs` if `pkgs` arg available. Or package accepts `lib, stdenvNoCC, writeShellApplication, neovimNightly, pkgs, ...` likely works. If not, could take `callPackage ./_nvim-deps.nix` with explicit? Plan doesn't need exact arg details maybe mention helper.

Also maybe avoid factoring list and just say package's dependency set matches module's curated list; but drift risk could be handled with test or comment. Factor is nice.

Need include config tests? Maybe add a NixOS test file `test/nixos/packages/nvim.nix`? collectSuites recurses? Need inspect _lib collectSuites to know. Not needed plan detail maybe say add eval assertions in editors-vim or new suite.

Let's think about package wrapper creating symlinks: Nix package output should maybe not have wrapper writing config on first run? Could instead install package with a `nvim-magi` launcher that uses `NVIM_APPNAME=nvim-magi` and assumes config linked at `$XDG_CONFIG_HOME/nvim-magi`? But wrapper can handle setup idempotently. Need be careful concurrency: two nvim launched at once both symlinking maybe okay with ln -sfn; lock copy if absent using noclobber/mv. Could use shell script. Also preserve user lockfile. What if package updates and adds new spec files—symlink dirs at top-level means entire `lua` directory symlinked so new files automatically; init.lua symlink new; only lockfile copy stale. Fine. Top-level entries: after, autoload, colors, compiler, indent, lua, queries, spell, syntax, tests?, `.editorconfig`, `.luacheckrc`, `.luarc.json`, `.stylua.toml`, `AGENTS.md`, `init.lua`, `Makefile`, `README.md`; tests maybe okay. We can symlink all except lockfile. Lockfile new package updates: wrapper could compare stored package lock with previous seeded lock. Simpler: if config dir doesn't exist or has no lockfile copy seed; if package lock changed and user lock equals previous package lock, update copy; store marker of last seeded lock hash in e.g. `$config_dir/.magi-pack-lock-seed`. Could include in plan optional. Maybe avoid over-detailed.

Do we need modify config/nvim for standalone? With symlink config approach no; maybe just package wrapper. But one issue: config `lua/minimal/plugin/im/backends/init.lua` scans `stdpath('config')` for backends; with symlink tree config path has lua dir symlink so works. core/pack scans same; lock at config root writable; good. Builtin specs path returns stdpath config; if any plugin spec path used for source files under config? `M.path` for builtins returns stdpath config which is symlink tree; okay. Runtime `colors/default` works. No config changes needed! Great. That's likely elegant.

Only catch: when wrapper symlinks `lua` directory into `$HOME/.config/nvim-magi/lua`, `stdpath('config')` is `$HOME/.config/nvim-magi`; config file `init.lua` symlink path resolved maybe debug source? not important. User can edit package config? no; nix update updates symlink automatically (since symlink target store changes next run when wrapper re-links? Wait symlink target is store path `/nix/store/new.../share/nvim-config/lua`; if wrapper runs new package version, `ln -sfn` updates link target. Good). Lockfile copy stale but plugin files remain; if specs new plugin added, vim.pack will use existing lock missing new? It will compare specs and install new plugin at version; writes new lock to writable copy. If lock old missing newly pinned revision for existing plugin update maybe fine. No need complex.

What about wrapper package name and attribute:
- `packages/nvim.nix` -> `packages.nvim`, binary `nvim`.
- `mainProgram = "nvim"` for `nix run`.
- `description = "Neovim nightly with my config and toolchain"` etc; license maybe none? meta platforms x86_64-linux; sourceProvenance? configs no.
- `nix shell .#nvim` gives `nvim` in PATH. Maybe also expose `nvim-magi` alias? Not required; could mention if user wants default appname separate. Maybe wrapper binary named `nvim` means inside `nix shell .#nvim`, running `nvim` uses package; yes.

Question to user: Should `nix run .#nvim` use config with full dependency set (including LSPs) or a lean set? And plugin strategy online vs pinned. Maybe present recommended plan and ask two questions. Since plan mode we need not implement; final response should include plan. Let's maybe use question tool? The instructions say use question tool to ask user questions if needed. But we can just write planned proposal and ask in text; question tool can structure options nicely. However final answer should be readable. I can use question tool with 2 questions maybe. But after tool response? We can't wait? question tool returns user answer? It would pause. The user is here presumably; but better provide plan with questions inline? The system says in Plan mode discuss plan directly; question tool acceptable. I think just write a concise plan and ask the key decision. Maybe no need to call tool because free-form response allows user to answer. But structured question maybe good. Let's decide if ambiguity is important enough. Plugin handling is key; if we recommend online vim.pack maybe user may be fine. Could say "Plan (assuming first-run vim.pack install; say if you want plugins vendored offline)" and ask. That's direct.

Let's ensure we mention why not `wrapNeovimUnstable`: it sets VIMINIT, skips config init; and config discovers specs from stdpath config so full tree needs to be there. Our wrapper uses symlinked config under isolated NVIM_APPNAME appname; no VIMINIT. Mention config itself unchanged except maybe no changes; package setup writes links and lock copy. Maybe package copies not symlink? Let's reason if top-level symlink to read-only store directories plus writable lockfile works with vim.pack: `stdpath('config')/nvim-pack-lock.json` real writable file; `lua/` symlink; `after/` symlink; plugin paths under data real writable. Yes. Could use `ln -sfn` on entries. Need handle `.luacheckrc` etc maybe only runtime entries; symlink all top-level entries except lockfile. Tests maybe symlink too.

Wrapper shell script:
```
export NVIM_APPNAME=nvim-magi
xo=${XDG_CONFIG_HOME:-$HOME/.config}/nvim-magi
mkdir -p "$xo"
for entry in ${config}/* ${config}/.[!.]*; do
  base=...
  [ "$base" = nvim-pack-lock.json ] && continue
  ln -sfn "$entry" "$xo/$base"
done
[ -e "$xo/nvim-pack-lock.json" ] || cp ${config}/nvim-pack-lock.json "$xo/"
export PATH=${makeBinPath deps}:$PATH
export QML_IMPORT_PATH=...
exec ${neovimNightly}/bin/nvim "$@"
```
Potential glob on hidden files in shell; use `find` or Nix generated script. But plan not code. Or `cp -as`? No.

Alternatively symlink entire config dir as `$XDG_CONFIG_HOME/nvim-magi`? Can't because lockfile write; could symlink config dir then replace lockfile? If config root symlink to read-only store, cannot create lock file inside store. So wrapper-managed dir with per-entry links is right.

Config data shared with appname `nvim-magi`; if user sets NVIM_APPNAME preexisting it gets overridden. Fine.

Could wrapper instead set `NVIM_APPNAME=nvim` and config path override? Would collide with user's config; separate needed. Mention isolated dirs `~/.config/nvim-magi`, `~/.local/share/nvim-magi`, etc.

Deps factoring: `packages/_nvim-deps.nix` shared with modules/editors/vim.nix; includes all listed packages plus neovimNightly separately? Module also includes vim fallback, theme? In package include all runtime deps except `vim` fallback maybe not needed; neovim wrapper itself included. Should include `editorconfig-core-c` etc. Existing module user.packages includes `vim`; package need not include vim. Could shared helper return both? Maybe helper returns list including vim? package could ignore/filter vim? Better helper `nvimDeps = pkgs: [...]` excluding nvim/vim; module adds `vim` separately; package adds wrapper. Include QML_IMPORT_PATH derivation from qtdeclarative in helper maybe return attrset `{ packages; qmlImportPath; }`? Could keep QML path computed from pkgs.qt6.qtdeclarative. Plan high-level.

Also theme `ink`: package can't generate active palette because theme pipeline belongs to Magi; default colors fallback. Mention maybe not included; colors/default works. If user wants ink in package maybe could generate default? Not necessary.

Testing plan:
- `nix fmt` (treefmt).
- `nix build .#nvim` (or `nix run .#nvim -- --headless`? package wrapper; maybe test `nix run .#nvim -- --version`? Since config init? `--version` doesn't load init. Could test `nix run .#nvim -- --headless +qa` with temp HOME/XDG dirs to ensure config loads and creates links, no error). But plugin install prompt on fresh data would try? `nvim --headless +qa` with no files and missing plugin root triggers pack.add all specs in core/pack (because not fs_stat root) and will prompt install; headless may hang or default? To test startup without network set `NVIM_NO3RD=1` maybe config disables plugin setup. `NVIM_NO3RD=1 nix run .#nvim -- --headless +qa` should boot. Could test with existing config. Plan include smoke test.
- `magi test nixos` for updated module/package tests. Add eval test to test/nixos/modules/editors-vim.nix or new `test/nixos/packages.nix` checking package exists, meta.mainProgram nvim, config tree reference/deps maybe. Need know `packages` tests can access flake.packages? evalConfig presets include self.packages probably. Could write test that package `nvim` can be evaluated and its wrapper derivation has expected metadata. Maybe a `packages/nvim.nix` test only evaluation.

Potential build issue: wrapping `neovimNightly` with wrapper script means plugin build toolchain includes `cargo`, `rustc`, `nodejs`, `python3`, `gnumake`, `gcc` etc; all on PATH. Good. `python3Packages.pynvim` maybe wrapper Python environment? Existing module puts pynvim as package in user packages but Python provider needs pynvim on PYTHONPATH? NixOS module likely python3.withPackages? Wait user.packages includes python3 and python3Packages.pynvim separately; pynvim installed into system profile python? NixOS wraps Python? Actually python3Packages.pynvim on PATH maybe nvim's Python provider finds via `python3` and checks import pynvim; without PYTHONPATH might fail unless python3.withPackages? Existing setup maybe works via profile site-packages? Nix user packages environment puts pynvim under share? Hmm maybe wrapper should use `python3.withPackages (ps: [ps.pynvim])` and set PATH to that python first so provider works. Existing module lists python3 and python3Packages.pynvim as separate packages; likely NixOS environment's python3 may not see pynvim? Maybe `nixpkgs` python3 package's `python3Packages.pynvim` isn't on path as module. But not our concern; we can include same deps maybe improve by wrapper setting PYTHONPATH? For standalone package, make sure pynvim accessible. Could use `python3.withPackages (ps: [ps.pynvim])` in PATH. Mention in plan maybe reuse deps but ensure Python provider: use Python env with pynvim. Not necessary? Let's check config uses pynvim for shlex split; if missing feature may degrade. Good to include.

Also `vim.pack` requires `git`; included.

Final response structure:
- What I found / constraints
- Proposed packaging design
- Files to change
- Plugin behavior assumption / open question
- Validation

Ask: "Does that match what you want, or do you want the locked plugins vendored into the Nix package so `nix run` is offline/no first-run prompt?" Also maybe full deps vs lean. Could phrase two bullets.

Need not use plan file. Ensure not say implement. Let's draft concise but enough detail.

Maybe mention `nix run .#nvim` / `nix shell .#nvim`. If user asks package name maybe propose `nvim`. Could say if you'd rather call it `nvim-magi` while still shipping `nvim` binary, easy adjust.

Let's write final.

## Proposed plan

`config/nvim` already expects the **whole tree on `stdpath('config')`**: `core/pack.lua` scans `stdpath('config')/lua/minimal/pack/specs/{start,opt}`, `im/backends` scans `stdpath('config')`, and `vim.pack` reads/writes `stdpath('config')/nvim-pack-lock.json`. So a simple `wrapNeovimUnstable`/`VIMINIT` wrapper won’t work — and `VIMINIT` makes nvim skip `init.lua` anyway.

### 1. Add `packages/nvim.nix` → `packages.<system>.nvim`

A wrapper around the existing `neovim-nightly` input that:

- Creates an isolated app dir using `NVIM_APPNAME=nvim-magi`:
  - config: `$XDG_CONFIG_HOME/nvim-magi`
  - data/plugins: `$XDG_DATA_HOME/nvim-magi`
  - cache/state similarly isolated
- On launch, populates `$XDG_CONFIG_HOME/nvim-magi` with symlinks to the store’s `config/nvim` tree (`init.lua`, `lua/`, `after/`, `colors/`, etc.), except:
  - `nvim-pack-lock.json` is copied as a real writable file (seeded once from the package), because `vim.pack` writes to it.
  - Re-running the wrapper refreshes symlinks after a flake update, while preserving the user’s lockfile.
- Runs the wrapped nightly nvim (`bin/nvim`) with all runtime tools prepended to `PATH`.
- Sets `QML_IMPORT_PATH` for `qmlls`, matching `modules/editors/vim.nix`.
- Leaves `NVIM_NF` opt-in via the user’s environment.
- `meta.mainProgram = "nvim"` so both work:
  - `nix run .#nvim -- file...`
  - `nix shell .#nvim` then run `nvim`

### 2. Share the dependency list with the NixOS module

The dependency list currently lives inline in `modules/editors/vim.nix`. Factor it into something like `packages/_nvim-deps.nix` (underscore so `mapModules` skips it) so the standalone package and the Magi module can’t drift:

- Core: `git`, `fd`, `ripgrep`, `fzf`, `xclip`
- Treesitter: `gcc`, `tree-sitter`
- Builds: `gnumake`, `cargo`, `rustc`, `nodejs`, Python with `pynvim`
- Images: `imagemagick`, `ghostscript`
- Lint/format: `stylua`, `luacheck`
- Curated LSPs/formatters from `vim.nix`, including `qt6.qtdeclarative`

`modules/editors/vim.nix` keeps its `vim` fallback and live-checkout symlink; the package wrapper adds the config snapshot and toolchain.

### 3. Wire the nightly input into the package

Packages currently don’t receive flake inputs. I’d pass the nightly neovim derivation (or `self.inputs`) through `withPkgs` in `lib/nixos.nix` / `flake.nix` so `packages/nvim.nix` uses the same `neovim-nightly` package as the module, not `pkgs.neovim`.

### 4. Tests and verification

- Add evaluation coverage alongside `test/nixos/modules/editors-vim.nix` (or a small package suite): package evaluates, `mainProgram` is `nvim`, and it uses the nightly neovim input.
- Update/add module assertions if dependency plumbing moves.
- Verify with:
  - `nix fmt`
  - `nix build .#nvim`
  - `NVIM_NO3RD=1 nix run .#nvim -- --headless +qa` in a temporary `HOME`/`XDG_*` to verify config bootstrap without network
  - `magi test nixos`

## One decision needed

Plugins are currently installed and built by `vim.pack` on first launch (it clones from GitHub, runs cargo/npm/compiler builds, and stores everything under `stdpath('data')`). My default plan is to **keep that behavior**: the package ships config + toolchains, and the first real launch asks/installs pinned plugins into `~/.local/share/nvim-magi`, same as on Magi.

The alternative is to also vendor all plugins from `nvim-pack-lock.json` at Nix build time so first launch is prompt-free/offline. That’s significantly heavier because several plugins have build steps with network dependencies (blink’s cargo build, markdown-preview’s `npm install`, etc.).

Should I plan around the normal first-run `vim.pack` install, or do you want the locked plugins pre-vendored into the package?

---

## User

Go for the vim.pack install.

---

## Assistant

_Thinking:_

We need implement. Need switch from plan to execute. User approved normal vim.pack install. Need implement carefully. Let's inspect relevant files and nix environment. Note nix not in shell PATH earlier; maybe need `nix develop`? AGENTS says nix develop. Check files. We should create packages/nvim.nix, packages/_nvim-deps.nix, update lib/nixos.nix or flake.nix, modules/editors/vim.nix to use helper, tests. Need ensure formatting treefmt, maybe run tests via nix develop? Shell earlier no nix; maybe PATH lacks nix? Let's inspect environment.

**Tool: shell**

**Input:**
```json
{
  "command": "echo $PATH; command -v nix || true; ls /nix/var/nix/profiles/default/bin 2>/dev/null | head; command -v magi || true; git status --short"
}
```

/home/gerson/.luarocks/bin:/home/gerson/.local/share/go/bin:/home/gerson/.local/opt/go/bin:/home/gerson/.jbang/bin:/usr/lib/jvm/java-25-openjdk/bin:/home/gerson/.cabal/bin:/home/gerson/.ghcup/bin:/home/gerson/.cargo/bin:/home/gerson/.opencode/bin:/home/gerson/.local/bin:/home/gerson/bin:/usr/local/bin:/usr/bin:/usr/bin
## main...origin/main


**Tool: shell**

**Input:**
```json
{
  "command": "sed -n '1,180p' modules/editors/vim.nix; echo ===; sed -n '150,200p' lib/nixos.nix; echo ===; cat flake.nix"
}
```

## modules/editor/vim.nix
#
# (neo)vim is my go-to editor. I am a vimmer at heart, after all.
{
  self,
  lib,
  config,
  pkgs,
  ...
}:
with lib;
with self.lib; let
  cfg = config.modules.editors.vim;
  # Nightly (0.13+) for config/nvim's vim.pack + latest APIs. Taken as a
  # package, not the input's overlay, which can mismatch the bundled
  # tree-sitter vendor hash. Taken unwrapped, not run through
  # wrapNeovimUnstable: the wrapper exports VIMINIT pointing at its generated
  # init, and a set VIMINIT makes nvim skip ~/.config/nvim/init.lua entirely
  # ($MYVIMRC stays empty, only plugin//after/ dirs still load).
  neovimNightly = self.inputs."neovim-nightly".packages.neovim;
in {
  options.modules.editors.vim = {
    enable = mkBoolOpt false;
    nerdFonts = mkOpt' types.bool false ''
      Enable nerd-font icons in nvim. Sets $NVIM_NF, which
      config/nvim/lua/minimal/core/opts.lua reads at startup (any value
      enables it; the terminal must also render a nerd font).
    '';
  };

  config = mkIf cfg.enable {
    user.packages = with pkgs; [
      editorconfig-core-c
      neovimNightly
      vim # fallback when nvim is unusable; config/vim/vimrc is Bekaboo/dot's .vimrc

      ## Finder / core (fzf-lua hard-errors without fzf; fd/rg fall back to find/grep)
      git
      fd
      ripgrep
      fzf

      ## For nvim-treesitter (grammars compile on demand via :TSInstall)
      gcc
      tree-sitter

      ## Clipboard provider (stock pkgs.neovim's wrapper supplies this; the
      ## unwrapped nightly needs it on PATH for unnamedplus to work)
      xclip

      ## Image previews (image.nvim's SIXEL backend; ghostscript renders PDFs)
      imagemagick
      ghostscript

      ## Plugin build toolchains (blink.cmp, LuaSnip, markdown-preview, molten)
      gnumake
      cargo
      rustc
      nodejs
      python3
      python3Packages.pynvim

      ## Config lint (config/nvim/Makefile)
      luaPackages.luacheck
      stylua

      ## Language servers, linters and formatters (curated subset of
      ## config/nvim/after/lsp; the rest resolve from PATH when installed)
      bash-language-server
      lua-language-server
      efm-langserver
      nil
      nixd
      alejandra
      # nixd formats Nix with this (config/nvim/after/lsp/nixd.lua); alejandra
      # is what `nix fmt` (treefmt) uses.
      nixfmt
      statix
      deadnix
      jq # deadnix JSON -> efm via jq (also used by terraform validate)
      marksman
      yaml-language-server
      ruff
      pyright
      gopls
      rust-analyzer
      clang-tools
      shellcheck
      shfmt
      # qmlls/qmllint/qmlformat for QML (config/nvim/after/lsp/qmlls.lua).
      qt6.qtdeclarative
    ];

    # Symlink the whole config/nvim tree out of $XDG_CONFIG_HOME/nvim so edits
    # take effect without a rebuild. Nyx uses native vim.pack with
    # stdpath('config')/lua/... spec discovery, so a single-file init.lua shim
    # would break spec collection -- the full tree must be on stdpath.
    home.configLink."nvim" = "${config.magi.configDir}/nvim";

    # ShellCheck reads $XDG_CONFIG_HOME/shellcheckrc (or ~/.shellcheckrc); the
    # shellcheck LSP above and plain CLI use share it.
    home.configLink."shellcheckrc" = "${config.magi.configDir}/shellcheckrc";

    # Plain vim's fallback config (Bekaboo/dot's .vimrc), snapshotted into the
    # store. Interactive shells still alias vim -> nvim below.
    home.file.".vimrc".source = "${self.configDir}/vim/vimrc";

    # The ink colorscheme is rendered from the active palette into nvim's site
    # dir; it is never written into the checkout. config/nvim/colors/default.lua
    # stays as the plain fallback for a bare nvim.
    modules.wm.theme.files.nvim = {
      input_path = "${config.magi.configDir}/theme/ink.template.lua";
      output_path = "${config.home.dataDir}/nvim/site/colors/ink.lua";
    };

    environment.shellAliases = {
      vim = "nvim";
      v = "nvim";
    };

    # config/nvim/lua/minimal/core/opts.lua gates its nerd-font icon set on
    # this being present; any value counts, so "1" is just conventional.
    #
    # qmlls (config/nvim/after/lsp/qmlls.lua) runs with `-E`, i.e. it reads
    # this variable for QML module dirs. The store binary does not infer its
    # own QML prefix, so qtdeclarative is explicit.
    environment.sessionVariables = mkMerge [
      (mkIf cfg.nerdFonts {
        NVIM_NF = "1";
      })
      {
        QML_IMPORT_PATH = concatMapStringsSep ":" (p: "${p}/lib/qt-6/qml") [
          pkgs.qt6.qtdeclarative
        ];
      }
    ];
  };
}
===
              pkgs = pkgsFor host.system;
            };
          }
      )
      hosts;

    # callPackage first: the platform filter reads meta off the built
    # derivation, not off the package function.
    withPkgs = system: extraArgs: packageAttrs: let
      pkgs = pkgsFor system;
    in
      filterAttrs (_: v: !(v ? meta.platforms) || (elem system v.meta.platforms)) (
        mapAttrs (_: v: pkgs.callPackage v ({self = self.packages.${system};} // extraArgs)) packageAttrs
      );

    # Drops empty systems so 'nix flake show' won't show them
    bySystem = fn: filterAttrs (_: v: v != {}) (genAttrs systems fn);

    # treefmt-nix evaluation per system. `treefmt` is a treefmt-nix module
    # (e.g. ./treefmt.nix); the wrapper becomes `nix fmt` and the check
    # makes `nix flake check` fail on unformatted code.
    treefmtEval = system: inputs.treefmt-nix.lib.evalModule (pkgsFor system) treefmt;

    perSystem = {
      apps = bySystem (_: apps);
      # tests need this flake's inputs
      checks = bySystem (
        system:
          (withPkgs system {flake = self;} checks)
          // optionalAttrs (treefmt != null) {
            formatting = (treefmtEval system).config.build.check self;
          }
      );
      devShells = bySystem (system: withPkgs system {} devShells);
      packages = bySystem (system: withPkgs system {} packages);
      formatter =
        if treefmt == null
        then {}
        else bySystem (system: (treefmtEval system).config.build.wrapper);
    };
  in
    (removeAttrs flake [
      "apps"
      "checks"
      "devShells"
      "hosts"
      "modules"
      "packages"
      "systems"
      "treefmt"
    ])
===
# flake.nix --- the heart of my dotfiles
#
# Welcome to ground zero. Where the whole flake gets set up and all its modules
# are loaded.
{
  description = "A grossly incandescent nixos config.";

  inputs = {
    # Core dependecies
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    agenix.url = "github:ryantm/agenix";
    agenix.inputs.nixpkgs.follows = "nixpkgs";
    disko.url = "github:nix-community/disko";
    disko.inputs.nixpkgs.follows = "nixpkgs";

    # Extras (imported directly by modules/hosts that need them)
    # Nightly neovim for config/nvim (vim.pack + 0.13+ APIs). Used as a
    # package, not an overlay: as an overlay it can mismatch the bundled
    # tree-sitter vendor hash when our treesitter differs from its expected.
    neovim-nightly.url = "github:nix-community/neovim-nightly-overlay";
    neovim-nightly.inputs.nixpkgs.follows = "nixpkgs";
    nixos-hardware.url = "github:nixos/nixos-hardware";
    llm-agents.url = "github:numtide/llm-agents.nix";

    treefmt-nix.url = "github:numtide/treefmt-nix";
    treefmt-nix.inputs.nixpkgs.follows = "nixpkgs";
  };

  nixConfig = {
    extra-substituters = [
      "https://nix-community.cachix.org"
      "https://cache.numtide.com" # llm-agents
    ];
    extra-trusted-public-keys = [
      "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
      "niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g="
    ];
  };

  outputs = inputs:
    with import ./lib {inherit (inputs.nixpkgs) lib;};
      mkFlake inputs {
        systems = ["x86_64-linux"];

        hosts = mapHosts ./hosts;
        modules.default = import ./.;

        apps.install = mkApp "${inputs.self.packages.x86_64-linux.installer}/bin/install";
        devShells.default = import ./shell.nix;
        checks = mapModules ./test import;
        overlays = mapModules ./overlays import;
        packages = mapModules ./packages import;
        templates = import ./templates;
        treefmt = ./treefmt.nix;
      };
}


**Tool: shell**

**Input:**
```json
{
  "command": "cat treefmt.nix; echo ===; cat test/nixos/modules/editors-vim.nix"
}
```

# treefmt.nix --- formatter config for `nix fmt` (see https://github.com/numtide/treefmt-nix)
#
# `nix fmt` formats the tree; the `formatting` flake check fails when anything
# is unformatted, so `nix flake check` enforces it in CI.
{...}: {
  projectRootFile = "flake.nix";

  # Nix (nixfmt is also what modules/editors/vim.nix installs)
  programs.alejandra.enable = true;

  # Lua, mirroring config/nvim/.stylua.toml
  programs.stylua.enable = true;
  programs.stylua.settings = {
    column_width = 79;
    indent_type = "Spaces";
    indent_width = 2;
    quote_style = "AutoPreferSingle";
  };

  # Shell: shfmt formats *.sh/*.bash. shellcheck is deliberately NOT gated:
  # it reports pre-existing findings in 8 scripts (SC2068 on POSIX $@,
  # SC2034 in vendored ranger/scope.sh, SC2145) that need their own change.
  # shellcheck stays available via modules/editors/vim.nix.
  programs.shfmt.enable = true;

  # Markup and data
  programs.taplo.enable = true;
  programs.yamlfmt.enable = true;
  programs.jsonfmt.enable = true;
  programs.mdformat.enable = true;
  # Keep consecutive list numbering (1. 2. 3.) instead of mdformat's
  # default of rewriting every item to 1.
  programs.mdformat.settings.number = true;
  # Without frontmatter support mdformat renders a leading `---` block as a
  # thematic break and mangles it into a heading, destroying SKILL.md metadata.
  programs.mdformat.plugins = ps: [ps.mdformat-frontmatter];
  # Prettier covers only css/js/ts. NOTE: settings.formatter.*.includes
  # CONCATENATES with the module defaults (it cannot narrow), so narrow via
  # excludes, which take precedence. Without this prettier also claims
  # *.md/*.json/*.yaml and mangles prose (it eats glob stars: *.zsh -> _.zsh).
  programs.prettier.enable = true;
  settings.formatter.prettier.excludes = [
    "*.cjs"
    "*.html"
    "*.json"
    "*.json5"
    "*.jsx"
    "*.md"
    "*.mdx"
    "*.mjs"
    "*.scss"
    "*.tsx"
    "*.vue"
    "*.yaml"
    "*.yml"
  ];

  # StyLua only parses these with an explicit syntax: the default chokes on
  # the nvim tree's `goto`/labels, and the module's settings schema has no
  # `syntax` key, so pass it as a CLI flag (matches .stylua.toml).
  settings.formatter.stylua.options = [
    "--syntax"
    "LuaJIT"
  ];

  settings.global.excludes = [
    "*.janet" # no treefmt formatter exists for janet
    "*.template.lua" # theme/nix templates with {{ }} placeholders
    "config/nvim/nvim-pack-lock.json" # generated by vim.pack
    # Generated files (see AGENTS.md gotchas)
    "config/claude/data/refs/*"
    "*.meta.lua"
    # Vendored from upstream (see the README in each tree): keep their bytes so
    # a re-vendor stays a clean diff.
    "config/i3/*"
    "config/glyph/*"
    "config/conky/*"
    "config/picom/*"
    "config/dunst/*"
    "config/rofi/*"
    "config/gtk-3.0/*"
    "config/gtk-4.0/*"
    "config/x11/*"
    "config/theme/scripts/*"
    # Rewritten at runtime by the GLYPH Prefs surface, whose setters match on
    # exact strings: formatting them would break it.
    "config/glyph/prefs.json"
    "config/i3/prefs.conf"
  ];
}
===
# test/nixos/modules/editors-vim.nix --- tests for modules/editors/vim.nix
#
# config/nvim is Nyx's vim.pack tree (lua/minimal/*, after/lsp/*). It discovers
# plugin specs via stdpath('config')/lua/..., so the module must link the whole
# tree onto stdpath -- a single-file init.lua shim would break spec collection.
# The suite pins the link shape, the runtime closure, and the theme handoff.
{
  evalConfig,
  lib,
  pkgs,
  flake,
  system,
  ...
}:
with lib; let
  on = evalConfig [{modules.editors.vim.enable = true;}];
  off = evalConfig [{modules.editors.vim.enable = false;}];
  nf = evalConfig [
    {
      modules.editors.vim.enable = true;
      modules.editors.vim.nerdFonts = true;
    }
  ];

  names = map (p: toLower (p.pname or p.name or "")) on.user.packages;
  has = name: any (n: n == name || hasPrefix "${name}-" n) names;
  neovims =
    filter
    (
      p: (toLower (p.pname or "")) == "neovim" || hasPrefix "neovim-" (toLower (p.name or ""))
    )
    on.user.packages;
in {
  # The full tree lives on the live checkout, editable without a rebuild.
  testNvimIsLinkedWholeFromDotfiles = let
    link = on.home.configLink.nvim or null;
  in {
    expr = {
      link = link;
      live = link != null && hasSuffix "/config/nvim" link;
      noShim = !(on.home.configFile ? "nvim/init.lua");
    };
    expected = {
      link = on.magi.configDir + "/nvim";
      live = true;
      noShim = true;
    };
  };

  # Nothing linked when disabled.
  testDisabledLinksNothing = let
    links = filterAttrs (n: _: hasPrefix "nvim" n) off.home.configLink;
  in {
    expr = links;
    expected = {};
  };

  # vim.pack + fzf-lua + treesitter + builds + curated LSP set.
  testRuntimeClosureCoversNyxDeps = {
    expr = map has [
      "neovim"
      "fzf"
      "fd"
      "ripgrep"
      "gcc"
      "gnumake"
      "cargo"
      "rustc"
      "nodejs"
      "luacheck"
      "stylua"
      "bash-language-server"
      "lua-language-server"
      "efm-langserver"
      "nixd"
      "nixfmt"
      "statix"
      "deadnix"
      "jq"
      "marksman"
      "yaml-language-server"
      "ruff"
      "pyright"
      "gopls"
      "rust-analyzer"
      "clang-tools"
      "shellcheck"
      "shfmt"
      "xclip"
      "imagemagick"
    ];
    expected = map (_: true) (lib.range 1 30);
  };

  # The pipeline registers generated.lua in nvim's site dir for schemes without
  # a curated colorscheme; curated schemes still come from config/nvim/colors
  # and the everforest/gruvbox-material plugins.
  testNvimRegistersGeneratedTemplate = {
    expr = let
      t = on.modules.wm.theme.files.nvim;
    in {
      registered = on.modules.wm.theme.files ? nvim;
      generated = hasSuffix "/nvim/site/colors/ink.lua" t.output_path;
      notInCheckout = !(hasPrefix "${on.magi.dir}/" t.output_path);
    };
    expected = {
      registered = true;
      generated = true;
      notInCheckout = true;
    };
  };

  # vim/v aliases survive the port.
  testShellAliasesSurvive = {
    expr = {
      vim = on.environment.shellAliases.vim or null;
      v = on.environment.shellAliases.v or null;
    };
    expected = {
      vim = "nvim";
      v = "nvim";
    };
  };

  # $NVIM_NF only when opted in; config/nvim checks for its presence.
  testNerdFontsOptIn = {
    expr = {
      enabled = nf.environment.sessionVariables.NVIM_NF or null;
      default = on.environment.sessionVariables.NVIM_NF or null;
    };
    expected = {
      enabled = "1";
      default = null;
    };
  };

  # Exactly one neovim, and it's the nightly wrap -- not nixpkgs stable.
  # (Relational, so `nix flake update` on either input can't break it.)
  testNeovimIsNightlyNotStable = {
    expr = {
      count = length neovims;
      differs = map (p: (p.version or "unknown") != pkgs.neovim.version) neovims;
    };
    expected = {
      count = 1;
      differs = [true];
    };
  };

  # The neovim must be the input's package itself, not a wrapNeovimUnstable
  # product: the wrapper exports VIMINIT at its generated init, and any set
  # VIMINIT makes nvim skip ~/.config/nvim/init.lua ($MYVIMRC stays empty).
  testNeovimIsUnwrappedInput = {
    expr = elem flake.inputs."neovim-nightly".packages.${system}.neovim on.user.packages;
    expected = true;
  };
}


---

## Assistant

_Thinking:_

No nix binary? Weird /nix maybe not installed accessible? Let's check ls /nix.

**Tool: shell**

**Input:**
```json
{
  "command": "ls -ld /nix /nix/store 2>&1 | head; ls /nix/store 2>/dev/null | head; find / -maxdepth 4 -name nix -type f 2>/dev/null | head; command -v nix-shell || true; command -v direnv || true"
}
```

ls: cannot access '/nix': No such file or directory
ls: cannot access '/nix/store': No such file or directory


---

## Assistant

_Thinking:_

Interesting environment no Nix installed; cannot run nix build/format maybe. We can still write Nix and use nixfmt? Check binaries `alejandra`, `nixfmt`, etc maybe not. Filesystem maybe container lacking nix. We'll implement carefully and maybe run available lua checks? No nix. Need likely package correct.

Let's design implementation precisely.

Files:
1. packages/_nvim-deps.nix: shared dependencies. We need decide whether helper returns deps + qml path maybe. Could return list and helper function? Let's write:
```
# packages/_nvim-deps.nix -- packages config/nvim expects on PATH
#
# Shared by packages/nvim.nix (standalone `nix run`/`nix shell` wrapper) and
# modules/editors/vim.nix (Magi workstations), so the two can't drift.
{pkgs}: let
  inherit (pkgs) ...;
  python = python3.withPackages (ps: [ps.pynvim]);
in [
...
]
```
But module currently uses `with pkgs; [ ... python3 python3Packages.pynvim ...]`. If helper returns `python3.withPackages (ps: [ps.pynvim])` then module user packages gets python env with pynvim; test checks? Test only checks some package names not python3/pynvim. Does user package list need python3 separately? The `python3.withPackages` package name maybe python3-3.x-env; PATH includes python3 and pynvim available. Good. But module currently maybe expects python3 & pynvim; shared helper can include both? If include python env plus separate python3 maybe duplicate; but no harm. Better use `python3.withPackages (ps: [ps.pynvim])` only. Check existing tests maybe check user packages python? testNvimRuntimeClosure list doesn't include python3. Good.

However helper needs QML path for module env and wrapper. Could export function attributes? e.g.
```
# _nvim-deps.nix
{pkgs}: let ...
in {
  packages = [...];
  qmlImportPath = "${pkgs.qt6.qtdeclarative}/lib/qt-6/qml";
}
```
Then module:
```
deps = import ../../packages/_nvim-deps.nix { inherit pkgs; };
user.packages = [ vim ] ++ deps.packages;
...
QML_IMPORT_PATH = deps.qmlImportPath;
```
But module user.packages includes `neovimNightly` (unwrapped input) plus deps. Package wrapper uses `deps.packages` plus wrapper/neovim. Including `neovimNightly` in helper? Could helper take `neovim`? Better helper returns runtime deps excluding neovim and vim; both add their own:
- module adds `neovimNightly` and `vim` plus deps.packages.
- package wrapper adds neovimNightly in exec and deps.packages to PATH.
Also module's dependency test checks `"neovim"` in user packages; still there separately.
- Does package need `editorconfig-core-c`? module includes yes; helper includes.

`python3.withPackages` may cause package output name; no issue.

Need be careful `pkgs.qt6.qtdeclarative` path in module currently uses `pkgs.qt6.qtdeclarative`; helper same.

`packages/nvim.nix`:
Inputs from callPackage: `lib`, `pkgs` maybe? We can avoid `pkgs` direct by taking `callPackage`? Let's write function args with explicit standard:
```
{
  lib,
  stdenvNoCC,
  writeShellApplication,
  neovimNightly,
  ...
}: let
  deps = import ./_nvim-deps.nix { pkgs = ...; };
```
Need pkgs to call helper. Could avoid `pkgs` arg by making helper function accept explicit package set? We can change helper to be a *function* `{ pkgs, ... }` and package pass `pkgs` if available. Is `pkgs` auto arg? Let's verify from nixpkgs knowledge. `pkgs.callPackage` uses `callPackageWith pkgs` where `autoArgs = pkgs`; Does `pkgs` attrset contain key `pkgs`? In nixpkgs, `pkgs/top-level/default.nix` attribute set includes `pkgs = self;`? Let me recall: I have seen Nix expressions `{ pkgs, ... }:` passed through callPackage? Often in flakes people use `pkgs.callPackage ./foo.nix {}` with function `{ lib, stdenv, pkgs, ... }` and it works because nixpkgs has `pkgs` via `self`? I believe yes, `pkgs.pkgs` exists (alias to itself). But not 100%. Could avoid dependence by defining helper as a function that takes needed packages as arguments? e.g. `_nvim-deps.nix`:
```
{ pkgs }:
...
```
In package:
```
{ lib, stdenvNoCC, writeShellApplication, neovimNightly, pkgs ? import <nixpkgs> {} ...}
```
No.

Could pass `pkgs` from flake extraArgs to all packages: modify `withPkgs` packages call `withPkgs system {neovimNightly = ...; pkgs = pkgsFor system;}`? But `withPkgs` defines pkgs local and passes args. We can pass `pkgs` explicitly to packages or just pass `deps`? Actually modify `lib/nixos.nix` packages invocation:
```
packages = bySystem (system: withPkgs system {neovimNightly = self.inputs."neovim-nightly".packages.${system}.neovim;} packages);
```
Could also pass `pkgs = pkgsFor system` as extraArg. But package calls `pkgs.callPackage` which passes pkgs perhaps existing; extraArg named pkgs would override? Extra args merge `({self...} // extraArgs)` and f (auto // args), so we can explicitly pass `pkgs = pkgsFor system`. Yet all packages get `pkgs` extra; ignored unless arg named. This is safe. But adding `pkgs` arg to package file would shadow package set and be passed; nice. Or avoid by using `pkgs` from closure? We can just explicitly pass `neovimNightly` and `pkgs` in lib/nixos.nix packages extraArgs:
```
packages = bySystem (system:
  let neovimNightly = self.inputs."neovim-nightly".packages.${system}.neovim;
  in withPkgs system {inherit neovimNightly; pkgs = pkgsFor system;} packages);
```
But `withPkgs` itself has `let pkgs = pkgsFor system; in ...`; duplicate. Could parameterize packages extraArgs globally:
```
packages = bySystem (system:
  withPkgs system {
    neovimNightly = self.inputs."neovim-nightly".packages.${system}.neovim;
  } packages);
```
Inside package use `pkgs`? We can pass `pkgs` to helper via `callPackage` by accepting function arg named e.g. `pkgs` might work; let's just add extra `pkgs = pkgsFor system;` too? Wait in `withPkgs` local `pkgs` defined; extraArgs is passed to callPackage; if extra has pkgs, function can take it. But maybe simpler `_nvim-deps.nix` accepts individual package derivations through helper? no.

We can write package file accepting `pkgs` and wire it in flake through no lib change? In flake.nix:
```
packages = mapModules ./packages import;
```
Could have package `nvim.nix` accept `lib, pkgs, ...`; likely callPackage does pass pkgs. Let's verify from nixpkgs source memory: `callPackageWith = autoArgs: fn: args: ... let auto = builtins.intersectAttrs (builtins.functionArgs f) autoArgs; in f (auto // args);` called `callPackage = callPackageWith pkgs;`. Is `pkgs` attrset including its own `pkgs`? In nixpkgs `pkgs/top-level/default.nix` has:
```
pkgs = ... // {
  lib = lib;
  config = config;
  overlays = ...;
  ...
}
```
Maybe `pkgs.pkgs` is not included; but `pkgs/top-level/all-packages.nix` might define `pkgs = self;`? I recall `pkgs.pkgsStatic`, `pkgs.pkgsCross`, not `pkgs.pkgs`. There is `pkgs.tests` etc. Not sure. Avoid risk by explicitly passing `pkgs = pkgsFor system` to packages? That also passes to all packages; no downside. But extraArgs already `self = self.packages.${system}`; can add `pkgs = pkgs` inside `withPkgs`? Actually `withPkgs` constructs args `({self = self.packages.${system};} // extraArgs)`. We can pass `{inherit pkgs;}` from perSystem:
`packages = bySystem (system: withPkgs system {inherit (pkgsFor system) ...} ...)` no. We can change withPkgs to maybe:
```
withPkgs = system: extraArgs: packageAttrs: let
  pkgs = pkgsFor system;
in ... mapAttrs (_: v: pkgs.callPackage v ({self = self.packages.${system}; inherit pkgs;} // extraArgs))
```
But passing `pkgs = pkgs` to callPackage for every package okay. However `pkgs` variable shadows? In attrset `inherit pkgs;` yields `pkgs = pkgs`. Could do that; but modifying all packages might affect packages with `...` only no issue. Existing packages no arg `pkgs`. But unnecessary if we can instead pass `deps = ...`? Better keep changes minimal to lib/nixos.nix: add `pkgs = pkgs;` maybe not needed if we pass neovim and dependencies via extra args. Let's design helper to take packages list via arguments? Actually we can write `_nvim-deps.nix` as:
```
{ pkgs }: ...
```
And in `packages/nvim.nix`, use `pkgs` arg. In `lib/nixos.nix`, update `withPkgs`:
```
pkgs.callPackage v ({self = ...; inherit pkgs;} // extraArgs)
```
Wait this passes `pkgs` to *every* package; no harm. But then check `pkgs` function arg could cause cycle? `pkgs` is fully instantiated attrset before call; fine. Could instead only pass `inputs`? Need neovim nightly passed. In flake.nix packages line could pass extra arg if we extend `withPkgs` call in perSystem:
```
packages = bySystem (system:
  withPkgs system {
    neovimNightly = self.inputs."neovim-nightly".packages.${system}.neovim;
  } packages);
```
`self` in `mkFlake` closure? In lib/nixos.nix perSystem is inside `mkFlake` function where `self` arg is flake self with `.inputs`, as used `nixpkgs ? self.inputs.nixpkgs`; yes.
Could avoid `pkgs` auto arg by in package function accept `lib, writeShellApplication, neovimNightly, callPackage, ...` and do:
```
deps = callPackage ./_nvim-deps.nix {};
```
Ah! `_nvim-deps.nix` can have function args `{ editorconfig-core-c, git, ... }: [ ... ]`, and callPackage itself passes the needed packages! Then module can also `import ../../packages/_nvim-deps.nix`? No, module has pkgs and could do `pkgs.callPackage ../../packages/_nvim-deps.nix {}`. That works and avoids pkgs arg entirely! Nice. `_nvim-deps.nix` function args all needed packages; returns attrset maybe `{ packages, qmlImportPath }`; callPackage auto supplies `qt6` etc. But `python3.withPackages` needs `python3` and `python3Packages` args. Define:
```
{
  editorconfig-core-c,
  git,
  fd,
  ...
  python3,
  python3Packages,
  qt6,
  ...
}: let
  python = python3.withPackages (ps: [ps.pynvim]); # or use python3Packages.pynvim? withPackages expects ps set; use python3.withPackages (ps: [ ps.pynvim ])
in {
  packages = [ ... python ... ];
  qmlImportPath = "${qt6.qtdeclarative}/lib/qt-6/qml";
}
```
But `pkgs.callPackage ./_nvim-deps.nix {}` from package file: we need `callPackage` arg passed? In package's callPackage context, there is no `callPackage` in autoArgs? Actually `pkgs.callPackage` is an attr of pkgs named `callPackage`; callPackage autoArgs includes `callPackage` (likely yes). Existing package e.g. packages/judge.nix uses `{callPackage, ...}: (callPackage ./_janet.nix {}).judge`, so yes callPackage is available! Great. So `_nvim-deps.nix` can be a callPackage-able function, used as:
- module: `deps = pkgs.callPackage ../../packages/_nvim-deps.nix {};` Wait `pkgs.callPackage` expects a path or function; path to `_nvim-deps.nix`; yes.
- package: `deps = callPackage ./_nvim-deps.nix {};`
This is idiomatic and no pkgs arg.

Need check module's list uses `python3Packages.pynvim` and `python3`; with helper, packages list include `python3.withPackages (ps: [ps.pynvim])`. But does `python3.withPackages` function exist arg `python3`? yes. The callPackage auto arg `python3Packages` not needed if using `ps` set. But to use pynvim package inside withPackages, use `python3.withPackages (ps: [ps.pynvim])`; `ps` set has pynvim. Good.
Could also keep `python3` and `python3Packages.pynvim` separately exactly matching old list; but pynvim not actually on Python path. Existing setup maybe NixOS's Python provider uses system python3? Better use env. But test runtime expects node etc only. Shared helper returning `python` environment name maybe `python3-3.12.8-env`; user.packages includes it. Fine.

Should helper return packages list only or attrset `{ packages; qmlImportPath; }`? Attrset nice:
```
{
  packages = [...];
  qmlImportPath = "${qt6.qtdeclarative}/lib/qt-6/qml";
}
```
Then module uses `deps.packages` and `deps.qmlImportPath`; package uses same. In module `environment.sessionVariables.QML_IMPORT_PATH = deps.qmlImportPath;` replacing concatMap grouping. Existing imports `concatMapStringsSep` maybe no longer used elsewhere; check module uses? only there. Removing import not issue `with lib` no unused warnings in Nix. Could simply leave QML path inline in helper. Good.

Potential issue `python3.withPackages` pynvim is a Python package; `ps.pynvim` exists. Fine.

Now package `packages/nvim.nix`. Need write Nix derivation wrapping nvim. Options:
- `writeShellApplication` requires bash, gives `shellcheck` check at build time by default; could be fine; script uses shell features maybe. `writeShellApplication` `runtimeInputs = deps.packages ++ [ neovimNightly ];` Then `exec nvim` resolves from runtimeInputs PATH. It also sets PATH to runtimeInputs automatically? writeShellApplication uses writeShellScriptBin with `runtimeInputs`? Actually `writeShellApplication { name; runtimeInputs; text; }` builds a shell script with `PATH=${makeBinPath runtimeInputs}:$PATH` and shellcheck. Good.
But wrapper also needs create symlink dir every launch; script with `set -euo pipefail` from writeShellApplication maybe. `runtimeInputs` includes coreutils `ln`, `mkdir`, `cp`? We can include coreutils explicitly in helper or wrapper inputs. `writeShellApplication` default PATH includes? It adds runtimeInputs only; build script uses bash builtins and external commands need coreutils. Include `coreutils` in runtimeInputs or use helper packages includes coreutils? Should include `coreutils` in wrapper runtimeInputs but not necessarily module user.packages (system has coreutils anyway). Could add `coreutils` to runtimeInputs; runtimeInputs also PATH for nvim children, so coreutils available. Better in helper packages include coreutils? Module user.packages may not need; but harmless. I'd add `coreutils` to wrapper runtimeInputs only maybe separate list; but wrapper needs `python` PATH etc from deps. Package can define `runtimeInputs = deps.packages ++ [ neovimNightly coreutils ];`. The PATH then includes everything.

Config tree: `${../config/nvim}` in package file path relative: packages/nvim.nix -> `../config/nvim`. When Nix imports package module path, `../config/nvim` resolves to repo `config/nvim` and copies into store as dependency. We can use it directly as target of symlinks: `${../config/nvim}/init.lua` etc. In Nix derivation build, store path of config tree is included because interpolated in script. Good. But script needs iterate entries at runtime including hidden files; can generate list in Nix at build time instead of shell glob? At Nix eval `builtins.readDir ../config/nvim` can enumerate; easiest robust: in package let `config = ../config/nvim; entries = builtins.attrNames (builtins.readDir config);` but including hidden files? readDir includes hidden yes. Then generate shell lines to symlink each entry except lockfile:
```
linkEntries = lib.concatStringsSep "\n" (map (name: ''
  ln -sfn ${lib.escapeShellArg "${config}/${name}"} "$app_config/${name}"
'') (filter (n: n != "nvim-pack-lock.json") entries));
```
Need determine directory vs file symlink with `ln -sfn` works for both; for existing directory symlink `ln -sfn target link` with GNU ln? `ln -sfn TARGET LINK` if LINK is symlink to directory, `-n` treats as normal file, replaces. If LINK currently actual dir? wrapper created symlink, okay. But if config dir pre-existing from prior version and entry is actual directory? On first run empty; if user had `~/.config/nvim-magi`? unlikely. Could use `ln -sfnT`? GNU `-T` no dereference target; `ln -sfn`. Fine.
Could also avoid listing files in Nix and shell loop using `for entry in ${config}/* ${config}/.[!.]* ...`; but Nix enum cleaner and ensures lock skipped. Hidden files included; use `lib.escapeShellArg`? In Nix string target is store path with safe chars; escape shell arg still good. `ln -sfn '${config}/${name}' "$app_config/${name}"` names from repo safe. We can generate.

At runtime:
```
appname=nvim-magi
export NVIM_APPNAME="$appname"
config_root="${XDG_CONFIG_HOME:-$HOME/.config}/$appname"
    mkdir -p "$config_root"
# symlink entries
...
# seed lockfile if absent
if [ ! -e "$config_root/nvim-pack-lock.json" ]; then
  cp ${config}/nvim-pack-lock.json "$config_root/nvim-pack-lock.json"
fi
# Wait: if user config dir exists but lock absent because previous config? cp yes.
# ensure write permission? cp default 0444 from store? cp copies mode? `cp` creates file with source mode modified by umask? Source in store is 0444; cp without -p creates destination mode source_mode & ~umask? GNU cp default mode is source mode masked by umask; 0444 & ~022 = 0444 read-only! Then vim.pack cannot write lock. Need `chmod u+w "$config_root/nvim-pack-lock.json"` after cp. Important! Also if existing lock maybe ensure? seed only; user wrote via vim.pack after chmod. Use `install -m 644`? `cp` + `chmod 644` or `install -m 0644`. coreutils `install`; use cp then chmod u+w. Or `cp --no-preserve=mode`? Simpler:
if [ ! -f ... ]; then cp ...; chmod u+w ...; fi
```
Actually file exists maybe from previous package? ensure writable? If user chmod? `[ -w ] || chmod u+w` perhaps. `vim.pack` writes via uv.fs_open trunc; requires write. Set `chmod u+w` every launch on lockfile okay (safety).
# Also config root symlinks: if symlink to store dirs read-only, no writes there.
```
# QML_IMPORT_PATH
export QML_IMPORT_PATH="${deps.qmlImportPath}" 
```
Should we preserve user's existing QML_IMPORT_PATH? Existing module sets explicitly; wrapper maybe prepend:
```
if [ -n "${QML_IMPORT_PATH:-}" ]; then export QML_IMPORT_PATH="...:$QML_IMPORT_PATH"; else export QML_IMPORT_PATH="..."; fi
```
Could just set to package path, matching module. Maybe prepend better but not necessary. Use `export QML_IMPORT_PATH="''${QML_IMPORT_PATH:+$QML_IMPORT_PATH:}${deps.qmlImportPath}"` escaping in Nix string. Simpler set exact.

# `NVIM_APPNAME`: if user passes NVIM_APPNAME? We want fixed; maybe `export NVIM_APPNAME=nvim-magi`. Could allow override? If user sets another app name config would not be found at their dir. Fixed.

# What about XDG_DATA_HOME etc if unset? `NVIM_APPNAME` appends to default; fine.
# `exec nvim "$@"`: runtimeInputs PATH includes `neovimNightly` whose bin is nvim; but could `nvim` resolve to wrapper itself recursively? Wrapper output bin path when in PATH may contain wrapper bin/nvim (when invoked via nix run, Nix may put only wrapper program path, not wrapper's bin dir in PATH? In `nix shell` wrapper's bin is in PATH, so `exec nvim` could resolve to itself infinite recursion! Important. Must exec absolute path `${neovimNightly}/bin/nvim` rather than `nvim`. Use `exec ${lib.getExe neovimNightly} "$@"` (lib.getExe returns /nix/store/.../bin/nvim). Great.
- runtimeInputs includes neovimNightly? If we exec absolute path, still include maybe no need but for child? Plugin builds may invoke nvim? They use current vim; include neovimNightly in PATH maybe helpful; but risk wrapper self? PATH includes wrapper's own bin from environment in nix shell; runtimeInputs prepends neovimNightly bin so `nvim` resolves real nightly, good actually. Include neovimNightly in runtimeInputs so subprocess `nvim` gets nightly not wrapper? Yes. But wrapper exec absolute anyway.
- `writeShellApplication` sets PATH with runtimeInputs; if runtimeInputs includes neovimNightly, PATH first neovim bin before wrapper bin? In nix shell PATH order: wrapper bin first, inside script script prepends runtimeInputs, so nvim resolves nightly. Good.
- Package output `writeShellApplication` has bin/nvim only. Meta:
```
meta = {
  description = "Neovim nightly with my config, isolated app dir, and toolchain";
  mainProgram = "nvim";
  platforms = ["x86_64-linux"];
};
```
Could set `passthru = { inherit config; };` maybe helpful; not necessary. Maybe tests want check config path? Could set `passthru.config = config;`? We can add `passthru = { inherit (neovimNightly) version; }`? no. Maybe `passthru.configDir = ../config/nvim;` useful for tests? Not needed.

Nix syntax check:
```
{
  lib,
  writeShellApplication,
  neovimNightly,
  coreutils,
  callPackage,
  ...
}: let
  deps = callPackage ./_nvim-deps.nix {};
  config = ../config/nvim;
  configEntries = builtins.attrNames (builtins.readDir config);
  linkEntries =
    lib.concatStringsSep "\n" (
      map (
        name: ''
          ln -sfn ${lib.escapeShellArg "${config}/${name}"} "$config_root/${name}"
        ''
      ) (lib.filter (name: name != "nvim-pack-lock.json") configEntries)
    );
in
  writeShellApplication {
    name = "nvim";
    runtimeInputs = deps.packages ++ [neovimNightly coreutils];
    text = ''
      export NVIM_APPNAME=nvim-magi
      config_root="''${XDG_CONFIG_HOME:-$HOME/.config}/$NVIM_APPNAME"
      mkdir -p "$config_root"

      ${linkEntries}

      # Seed a writable lockfile from the packaged tree once; vim.pack owns it
      # afterwards.
      if [ ! -f "$config_root/nvim-pack-lock.json" ]; then
        cp ${config}/nvim-pack-lock.json "$config_root/nvim-pack-lock.json"
      fi
      chmod u+w "$config_root/nvim-pack-lock.json"

      export QML_IMPORT_PATH=${lib.escapeShellArg deps.qmlImportPath}

      exec ${lib.getExe neovimNightly} "$@"
    '';
    meta = {...};
  }
```
Wait writeShellApplication `text` automatically adds `set -euo pipefail`; using `chmod` from coreutils in runtimeInputs yes. `ln`, `mkdir`, `cp` all coreutils. `$HOME` maybe unset? Usually set; XDG config fallback okay. `config_entries` includes `tests` symlink etc; okay.
But `lib.escapeShellArg` for target path: produces single quotes; fine. For name with hidden `.luacheckrc`; `"$config_root/.luacheckrc"` okay. Could use escape for name too though safe; names known no spaces; maybe use `lib.escapeShellArg` for both target and dest? Shell `$config_root/${name}` safe; names from repo not weird. Use `"$config_root"/${lib.escapeShellArg name}`? `"$config_root"/'name'` works; no need.

One issue `ln -sfn` updates symlink but if config root has `lua` symlink to dir and `ln -sfn target "$config_root/lua"` with GNU ln -n should replace symlink; yes. If destination is actual dir (maybe user manually had), fails; okay.

Potential issue store path config tree contains `tests` symlink? all fine.

Update `lib/nixos.nix`: where is best pass `neovimNightly`? Could instead package file take `flake`? Existing checks get `flake`; packages not. Modify `withPkgs` to add `neovimNightly` extra for all packages? Need `self.inputs."neovim-nightly".packages.${system}.neovim`: input's packages attr may be per-system or default? In module `self.inputs."neovim-nightly".packages.neovim` because `forSystem system` transformed inputs when mkMagi; raw `flake.inputs."neovim-nightly".packages` is likely attrset keyed system? neovim-nightly-overlay flake packages maybe `packages.x86_64-linux.neovim`? Existing test uses `flake.inputs."neovim-nightly".packages.${system}.neovim`, so raw is per-system. Good.
In `withPkgs` currently called for checks {flake=self;}, devShells {}, packages {}. We can update specifically packages line:
```
packages = bySystem (
  system:
    withPkgs system {
      neovimNightly = self.inputs."neovim-nightly".packages.${system}.neovim;
    } packages
);
```
But maybe simpler pass `flake = self` to packages too (like checks) and package file argument `flake`; then package accesses `flake.inputs."neovim-nightly".packages.${system}.neovim`; but needs system. Could get `stdenv.hostPlatform.system`; or pass neovimNightly directly cleaner. Should we name arg `neovim-nightly` or `neovimNightly`; Nix arg can be `neovim-nightly`? Function arg identifiers can include hyphen if quoted? use `neovimNightly`. Existing packages don't take. Modify `lib/nixos.nix` packages line with new extra arg. But doc comment maybe mention. Or modify flake.nix outputs to use custom packages? Better lib/nixos.nix. Add comment? maybe:
```
# packages get the nightly neovim input too; config/nvim's standalone
# wrapper needs the same 0.13+ binary as the NixOS module.
packages = bySystem (system:
  withPkgs system {
    neovimNightly = self.inputs."neovim-nightly".packages.${system}.neovim;
  } packages);
```
Should `self.inputs` in that scope refer flake self? Yes inside mkFlake `self` arg is flake outputs? Wait we saw `mkFlake = { self, nixpkgs ? self.inputs.nixpkgs, ... } @ inputs:`; `self.inputs` used to get flake inputs; in `withPkgs` currently uses `self.packages.${system}` where self is flake outputs; self.inputs exists. Good.

Update `modules/editors/vim.nix`:
```
with self.lib; let
  cfg = ...;
  deps = pkgs.callPackage ../../packages/_nvim-deps.nix {};
  neovimNightly = ...
in {
...
user.packages = with pkgs; [
  vim
] ++ [neovimNightly] ++ deps.packages;
```
Need keep ordering maybe test `neovims` filters all; exactly one neovim package? Before user.packages included neovimNightly and deps no nvim. Good. `vim` fallback. Could write:
```
user.packages =
  [
    neovimNightly
    vim
  ]
  ++ deps.packages;
```
`with pkgs` no longer needed in list; but module uses pkgs elsewhere only maybe no: `pkgs.qt6` replaced by deps. Could remove `with pkgs`; config module still gets pkgs arg used callPackage. Test `testRuntimeClosureCoversNyxDeps` includes all names from old list; helper includes `editorconfig-core-c`, `git`, etc. Check `"neovim"` name from neovimNightly pname maybe `neovim-unwrapped`? Existing test detects p.pname == neovim or hasPrefix neovim; neovimNightly package probably name neovim-0.13? It passed before. Good.
But module `neovimNightly = self.inputs."neovim-nightly".packages.neovim;` self is mkMagi forSystem transformed inputs, so `.packages.neovim` is per-system package. Keep unchanged.
`QML_IMPORT_PATH = deps.qmlImportPath;` no `concatMapStringsSep`; okay.
Potential issue `pkgs.callPackage ../../packages/_nvim-deps.nix {}` in module yields helper with packages; callPackage path relative to module file (`modules/editors/vim.nix` -> `../../packages/_nvim-deps.nix` correct: modules/editors -> up two = repo root packages). Good.
Helper `_nvim-deps.nix` arguments: include all packages used in old list plus `coreutils`? Module didn't include coreutils; maybe add to helper packages? If add coreutils to helper packages, module gets coreutils too; harmless but test not. Could keep coreutils only in wrapper runtimeInputs. Helper args need only old packages:
```
{
  editorconfig-core-c,
  git,
  fd,
  ripgrep,
  fzf,
  gcc,
  tree-sitter,
  xclip,
  imagemagick,
  ghostscript,
  gnumake,
  cargo,
  rustc,
  nodejs,
  python3,
  luacheck, # `luacheck` attr? Old list uses luaPackages.luacheck; callPackage arg can be `luacheck`? In nixpkgs top-level there is `luacheck` maybe from luaPackages? Old code specifically `luaPackages.luacheck`; safer helper take `luaPackages`, `stylua` etc.
  stylua,
  bash-language-server,
  lua-language-server,
  efm-langserver,
  nil,
  nixd,
  alejandra,
  nixfmt,
  statix,
  deadnix,
  jq,
  marksman,
  yaml-language-server,
  ruff,
  pyright,
  gopls,
  rust-analyzer,
  clang-tools,
  shellcheck,
  shfmt,
  qt6,
  ...
}:
```
Check `nixd`, `nil`, etc top-level packages yes. `luaPackages` top-level arg exists? In nixpkgs package functions can take `luaPackages`; yes. `python3` and pynvim: use `python3` arg and `python3.withPackages (ps: [ps.pynvim])`; does `python3.withPackages` make pynvim available if ps set is from same interpreter? yes.
`qt6` arg? nixpkgs has `qt6` package set; old code uses `qt6.qtdeclarative`; callPackage can pass `qt6` as attr? In nixpkgs top-level `qt6` exists yes. Or take `qt6Packages`? old uses qt6. Use `qt6`.
Return:
```
{
  packages = [
    editorconfig-core-c
    git
    fd
    ...
    (python3.withPackages (ps: [ps.pynvim]))
    luaPackages.luacheck
    ...
  ];
  qmlImportPath = "${qt6.qtdeclarative}/lib/qt-6/qml";
}
```
Wait old module included `python3` and `python3Packages.pynvim`; helper only env. Should we also keep separate `python3`? Not needed; env includes python3 symlink. But maybe `python3Packages.pynvim` used by something else with host `python3`? Python env is in profile and `python3` command resolves env's python, good.
Old list had `editorconfig-core-c` first; helper include.
Need `git` etc.

Does helper returning attrset with packages list get evaluated by `pkgs.callPackage` which expects derivation? No, callPackage just invokes function and returns result; used in module/package not as derivation directly, so attrset okay. Existing pattern? fine.

Tests:
- Existing test `testRuntimeClosureCoversNyxDeps` uses `names` map from `on.user.packages`; with helper package list plus neovimNightly/vim should pass. `luaPackages.luacheck` pname maybe "luacheck" yes. `python` env maybe extra.
- Add test for package in maybe new `test/nixos/modules/editors-vim.nix`? That suite tests module; package tests maybe create `test/nixos/packages.nix`? Need understand `evalConfig`/`presets` and how to get packages. `_lib.nix` provides `evalConfig`, `presets`, `flake`, `system`, etc. It doesn't expose packages? Could use `flake.packages.${system}.nvim` directly (flake is flake outputs? In testLib flake passed is `self` from mkFlake? In tests, `flake.inputs` etc works; `flake.packages.${system}` likely includes packages? `test/nixos/modules/editors-vim.nix` uses flake.inputs; yes flake is flake outputs. So new test file maybe `test/nixos/packages.nix`? But `collectSuites` recurses dirs; top-level `packages.nix` maybe suite name `packages`; test attrs must named test*. We can add tests to editors-vim maybe not package-specific. Better create `test/nixos/packages/nvim.nix`? `collectSuites ./` recursively? Let's inspect _lib collectSuites.

**Tool: shell**

**Input:**
```json
{
  "command": "sed -n '60,220p' test/nixos/_lib.nix; grep -n \"collectSuites\\|presets\\|evalConfig\" -n test/nixos/_lib.nix"
}
```

    // magiLib.dirsOf dir;

  # Evaluates a resolved host attrset. The primed variant keeps the whole
  # nixosSystem, for the tests that read an option's declaration (its type,
  # say) instead of hardcoding what it allows.
  evalSystem' = {
    host,
    hostName ? "test",
    self ? mkMagi {},
    extraModules ? [],
  }:
    flake.inputs.nixpkgs.lib.nixosSystem {
      system = host.system;
      specialArgs = {inherit self;};
      modules = magiLib.mkHostModules {
        inherit
          host
          hostName
          pkgs
          extraModules
          ;
      };
    };

  evalSystem = args: (evalSystem' args).config;

  # Applies a host out of `hosts` above without evaluating it into a NixOS
  # system. Use it to assert on what a host declares, as opposed to what its
  # evaluated configuration comes out as.
  applyHost = _hostName: {
    path,
    config,
  }: let
    self = mkMagi {hostDir = toString path;};
  in {
    inherit self;
    host = config {inherit lib self;};
  };

  # Applies and evaluates one host out of `hosts` above.
  #
  # Takes extra modules for the cases where a host cannot be evaluated purely as
  # written (see presets.hosts below).
  evalHost' = extraModules: hostName: hostAttrs: let
    applied = applyHost hostName hostAttrs;
  in
    evalSystem {
      inherit hostName extraModules;
      inherit (applied) self host;
    };

  evalHost = evalHost' [];

  # The floor every module eval needs: a user, a root filesystem, and enough
  # system to keep the module system quiet. Intentionally thin, so a test's own
  # modules are the only interesting input.
  baseModules = [
    {
      modules.profiles.user = "test";
      user.name = "test";
      system.stateVersion = "26.11";
      boot.loader.grub.enable = false;
      # default.nix defaults the root device but not its fsType, and profile
      # modules do read fileSystems (hardware/ssd.nix branches on whether any
      # filesystem is zfs), so a real host's hardware block has to be stood in for
      # here.
      fileSystems."/" = {
        device = "/dev/null";
        fsType = "ext4";
      };
      # Building manpages for every eval would dominate the runtime.
      documentation.enable = false;
      documentation.nixos.enable = false;
    }
  ];

  # Evaluates the root module tree (../../default.nix) against MODULES and
  # returns the resulting `config`. The workhorse of the modules/ suites.
  # evalModules' returns the whole nixosSystem instead, options and all.
  evalModules' = self: modules:
    evalSystem' {
      inherit self;
      host = {
        inherit system;
        config = {...}: {imports = baseModules ++ modules;};
      };
    };

  evalConfig' = self: modules: (evalModules' self modules).config;

  evalConfig = evalConfig' (mkMagi {});

  # The evaluations more than one suite reads. Every suite is joined into one
  # derivation, so one nix process evaluates them all and these are paid for
  # once rather than once per suite. They are the whole reason for sharing:
  # a full system eval is most of any suite's runtime.
  presets = {
    # The bare system whole, for the options a suite reads declarations off.
    nixos = evalModules' (mkMagi {}) [];
    bare = presets.nixos.config;
    i3 = evalConfig [{modules.wm.desktop = "i3";}];

    # Every host in hosts/, evaluated.
    hosts = mapAttrs evalHost hosts;
  };

  # Walks DIR for suites: every *.nix file, recursively, minus '_'-prefixed
  # names, '*.d' fixture directories, and default.nix.
  #
  # NOTE: Can't use mapModulesRec here; it recurses into every directory it
  # finds, so it would import lib/modules.d's fixtures as if they were test
  # suites.
  #
  # collectSuites :: path -> { <suite-name> = path; }
  collectSuites = root: let
    walk = prefix: dir:
      concatLists (
        mapAttrsToList
        (
          n: type: let
            name =
              if prefix == ""
              then n
              else "${prefix}-${n}";
            path = "${toString dir}/${n}";
          in
            if hasPrefix "_" n
            then []
            else if type == "directory"
            then
              (
                if hasSuffix ".d" n
                then []
                else walk name path
              )
            else if type == "regular" && hasSuffix ".nix" n && n != "default.nix"
            then [(nameValuePair (removeSuffix ".nix" name) path)]
            else []
        )
        (readDir dir)
      );
  in
    listToAttrs (walk "" root);

  # Runs one suite and returns a derivation that builds quietly on success.
  #
  # The stray-name guard is intentional: lib.runTests silently ignores any
  # attribute not named test*; a typo'd name is a test that silently never runs.
  mkSuite = name: tests: let
    strays = filter (n: !(hasPrefix "test" n)) (attrNames tests);
    failures = runTests tests;
    total = length (attrNames tests);
  in
    pkgs.runCommand "nixos-test-${name}"
    {
      passthru = {inherit tests failures strays;};
      passAsFile = ["report"];
      report =
        (optionalString (strays != []) ''
          ${toString (length strays)} test(s) are not named test*, so
          lib.runTests will never run them:
3:# NOTE: The '_' prefix keeps this file out of collectSuites' sweep.
8:#   { evalConfig, ... }: {
10:#       expr = (evalConfig [{ modules.wm.desktop = "i3"; }]).services.xserver.enable;
102:  # written (see presets.hosts below).
148:  evalConfig' = self: modules: (evalModules' self modules).config;
150:  evalConfig = evalConfig' (mkMagi {});
156:  presets = {
159:    bare = presets.nixos.config;
160:    i3 = evalConfig [{modules.wm.desktop = "i3";}];
173:  # collectSuites :: path -> { <suite-name> = path; }
174:  collectSuites = root: let


---

## Assistant

_Thinking:_

Could add test/nixos/packages/nvim.nix suite `packages-nvim`; testLib passes flake, system, lib, pkgs. Tests can inspect `flake.packages.${system}.nvim`. But evaluating package derivation requires evaluating wrapper; doable without build. Assertions:
- `pkg.meta.mainProgram == "nvim"` maybe meta attr after callPackage? `writeShellApplication` meta yes.
- `pkg.name` maybe "nvim" because writeShellApplication name "nvim". Check `pkg.name` equals? writeShellApplication probably `name = name` or `pname`? Could assert `pkg.meta.mainProgram`.
- Wrapper references config tree? Could inspect `pkg.drvPath` is string; not content. Could check `pkg.passthru` if expose config. Better add `passthru = { inherit config deps; };`? Exposing huge deps maybe okay; not needed. Could add `passthru.configDir = config;` maybe test `hasSuffix "/config/nvim" (toString pkg.passthru.configDir)`; and `pkg.passthru.appName = "nvim-magi"`? Maybe overkill. Tests could check `pkg.meta.mainProgram`, that it differs from pkgs.neovim? and wrapper's dependency closure includes e.g. `cargo`? Need inspect `pkg.buildInputs`? runtimeInputs isn't necessarily buildInputs; writeShellApplication makes `buildInputs`? Not certain. Could expose `passthru.runtimeInputs = ...`; but not necessary.

Maybe instead extend editors-vim test with test that helper shared list still covers? Already covers module. New package test:
```
{ flake, lib, pkgs, system, ... }:
with lib; let
  pkg = flake.packages.${system}.nvim;
in {
  testNvimPackageIsRunnable = {
    expr = {
      mainProgram = pkg.meta.mainProgram or null;
      platform = pkg.meta.platforms or [];
      isString = isString pkg.drvPath;
    };
    expected = { mainProgram="nvim"; platform=["x86_64-linux"]; isString=true; };
  };
  testNvimPackageUsesNightlyInput = {
    expr = pkg.name == ...? 
  };
}
```
Could test wrapper script content without building? A derivation's generated script may be in `pkg` via `writeShellApplication` builder not accessible until build. Could expose passthru cadence. Maybe simpler test package attr exists and meta mainProgram; also check `pkg.passthru.configDir` if we expose config path (but test path suffix check maybe flake source path weird). We can set `passthru = { inherit config deps; appName = "nvim-magi"; };` Not sure exposing `deps` attrset in passthru might cause flake check? Fine. But test could check `pkg.passthru.appName == "nvim-magi"` and config dir ends config/nvim. Good. Also test dependency list includes needed? `builtins.attrNames`? Maybe not needed.

Maybe avoid new test file to minimize; but AGENTS says tests. We can add tests to `test/nixos/modules/editors-vim.nix` for module plus new file `test/nixos/packages/nvim.nix` to pin package. Let's do.

Need consider `packages/nvim.nix` using `writeShellApplication` with shellcheck; shellcheck may warn about `$HOME`? No; `shellcheck` runs on script with `--shell=bash`; warnings maybe SC2155? We can write clean script. `writeShellApplication` adds `set -euo pipefail` and shellcheck. `config_root="''${XDG_CONFIG_HOME:-$HOME/.config}/$NVIM_APPNAME"` okay. `export QML_IMPORT_PATH='...'` generated single quoted. `ln -sfn ...` okay. `if [ ! -f ... ]` okay. `cp ...; chmod ...` but with `set -e`; use:
```
if [ ! -f "$lockfile" ]; then
  cp ${config}/nvim-pack-lock.json "$lockfile"
fi
chmod u+w "$lockfile"
```
Shellcheck sees unquoted Nix store path? store paths no spaces; we can quote via escapeShellArg or just single quotes from lib. Use `${lib.escapeShellArg "${config}/nvim-pack-lock.json"}`; Nix string interpolates single-quoted? escapeShellArg returns `'...'`. Fine.

But one subtlety: writeShellApplication runtimeInputs includes deps.packages which includes `python3.withPackages` etc huge but okay. `coreutils` maybe already in deps? helper packages includes? We can include coreutils in helper? Not needed but `runtimeInputs = deps.packages ++ [neovimNightly coreutils]`. Since helper returns attrset, `deps.packages`.

Could use `lib.makeBinPath` instead of writeShellApplication? writeShellApplication builds PATH using runtimeInputs; yes.

Nix `writeShellApplication` meta? `writeShellApplication` takes `meta` attr? It calls writeShellScriptBin? Does writeShellApplication accept meta? Let's recall nixpkgs `writeShellApplication` arguments: `{ name, text, runtimeInputs ? [], runtimeEnv ? {}, checkPhase ? ..., meta ? {}, ... }`; yes it accepts meta? I think `writeShellApplication` in nixpkgs pkgs/build-support/trivial-builders/default.nix (or writers) accepts meta? Let me recall definition:
```
writeShellApplication =
 { name,
   text,
   runtimeInputs ? [],
   runtimeEnv ? null,
   checkPhase ? null,
   excludeShellChecks ? [],
   extraShellCheckFlags ? [],
   bashOptions ? [ "errexit" "nounset" "pipefail" ],
   inherit meta;
   ...
 }
```
I think calls `writeTextFile { inherit name meta; executable = true; ... }`; meta supported. Existing packages use writeShellScriptBin with meta maybe. Safer use `writeShellApplication { name; ...; } // { meta = {...}; }`? Hmm overriding meta attr on derivation works too. Existing package psxtract uses `(writeShellScriptBin ...) // { meta = ...; }`. We can do same: `writeShellApplication {...} // { meta = {...}; passthru = {...}; }`? But passthru expected? Use `// { meta = ...; passthru = ...; }` safe; or writeShellApplication supports meta I'm fairly sure. To avoid risk use `//`. But `writeShellApplication` output pname? name "nvim"; meta override. We'll do:
```
(writeShellApplication {
  name = "nvim";
  runtimeInputs = deps.packages ++ [neovimNightly coreutils];
  text = ''...'';
}) // {
  passthru = { inherit config appName; };
  meta = {...};
}
```
Wait `writeShellApplication` maybe sets `meta.mainProgram`? override fine. Does overriding derivation attrs via `//` preserve `override` etc? not needed. For `nix run` mainProgram in meta. Good.
`appName = "nvim-magi";` variable used in script `export NVIM_APPNAME=${appName}` maybe `lib.escapeShellArg appName`. Use `configDir = ../config/nvim;` etc.
Need ensure `configEntries` filter includes only top-level; `builtins.readDir` returns attr names; sorted? lib.filter retains order maybe from builtins.readDir sorted; fine.
Potential issue hidden file `.editorconfig` dest becomes `$config_root/.editorconfig` okay.
Could use `ln -sfn` on directory target with `-n` supported by GNU coreutils; NixOS Linux yes. `ln -sfn target link` where link doesn't exist; okay.
Windows? x86_64-linux only.

Test package `passthru` maybe attr `inherit config appName;` if we set. Let's define:
```
passthru = {
  inherit config;
  inherit appName;
};
```
Actually `appName` in let. Fine.

What about `coreutils` passed via callPackage arg automatically; include in function args `coreutils`. Existing packages use `...`. Good.

Need maybe check `nix run .#nvim -- --version` works? We can't run nix. Could still test wrapper script manually by simulating? We can run `bash` maybe script uses target store path not available. Could test concept with local paths mentally.

Wait concern: wrapper symlinks `lua`, `after`, etc top-level from store. The store config tree path contains `nvim-pack-lock.json` excluded. `cp` source lockfile to user config; mode then chmod. Good.

But `vim.pack` may create/update other files inside config dir? It writes only lockfile. Plugin build functions might use `git restore .` in plugin path under data, not config. Good.

Concern: `NVIM_APPNAME=nvim-magi` means config directory `~/.config/nvim-magi`; the wrapper sets `NVIM_APPNAME` but uses `config_root` same; okay. If user has `XDG_CONFIG_HOME` unset but `HOME` weird; standard.

Concern: `home.configLink."nvim"` module config unaffected; regular `nvim` on Magi uses default appname `nvim` and live checkout. Package wrapper on Magi uses `nvim-magi`, isolated. Good.

Concern: test `testNeovimIsNightlyNotStable` expects exactly one neovim package in module user.packages. We keep module using `neovimNightly` direct. But `deps.packages` includes `python3.withPackages` maybe pname contains neovim? no. `tree-sitter` maybe pname "tree-sitter" not neovim. okay.
Module test `testNeovimIsUnwrappedInput` expects exact input package in user packages; we keep.
Module `user.packages` helper packages includes `vim`? We keep `vim` separately; module currently expects `vim` fallback package maybe test not. Good.

Should helper include `neovimNightly`? no.

Let's implement files.

**Tool: shell**

**Input:**
```json
{
  "command": "cat > packages/_nvim-deps.nix <<'EOF'\n# packages/_nvim-deps.nix -- packages config/nvim expects on PATH\n#\n# Shared by packages/nvim.nix (the standalone `nix run`/`nix shell` wrapper)\n# and modules/editors/vim.nix (Magi workstations), so the two sets can't drift.\n{\n  editorconfig-core-c,\n  git,\n  fd,\n  ripgrep,\n  fzf,\n  gcc,\n  tree-sitter,\n  xclip,\n  imagemagick,\n  ghostscript,\n  gnumake,\n  cargo,\n  rustc,\n  nodejs,\n  python3,\n  luaPackages,\n  stylua,\n  bash-language-server,\n  lua-language-server,\n  efm-langserver,\n  nil,\n  nixd,\n  alejandra,\n  nixfmt,\n  statix,\n  deadnix,\n  jq,\n  marksman,\n  yaml-language-server,\n  ruff,\n  pyright,\n  gopls,\n  rust-analyzer,\n  clang-tools,\n  shellcheck,\n  shfmt,\n  qt6,\n  ...\n}: {\n  packages = [\n    editorconfig-core-c\n\n    ## Finder / core (fzf-lua hard-errors without fzf; fd/rg fall back to find/grep)\n    git\n    fd\n    ripgrep\n    fzf\n\n    ## For nvim-treesitter (grammars compile on demand via :TSInstall)\n    gcc\n    tree-sitter\n\n    ## Clipboard provider (stock pkgs.neovim's wrapper supplies this; the\n    ## unwrapped nightly needs it on PATH for unnamedplus to work)\n    xclip\n\n    ## Image previews (image.nvim's SIXEL backend; ghostscript renders PDFs)\n    imagemagick\n    ghostscript\n\n    ## Plugin build toolchains (blink.cmp, LuaSnip, markdown-preview, molten)\n    gnumake\n    cargo\n    rustc\n    nodejs\n    # Pynvim is used by config/nvim's Python helpers (`shlex.split()` etc.).\n    (python3.withPackages (ps: [ps.pynvim]))\n\n    ## Config lint (config/nvim/Makefile)\n    luaPackages.luacheck\n    stylua\n\n    ## Language servers, linters and formatters (curated subset of\n    ## config/nvim/after/lsp; the rest resolve from PATH when installed)\n    bash-language-server\n    lua-language-server\n    efm-langserver\n    nil\n    nixd\n    alejandra\n    # nixd formats Nix with this (config/nvim/after/lsp/nixd.lua); alejandra\n    # is what `nix fmt` (treefmt) uses.\n    nixfmt\n    statix\n    deadnix\n    jq # deadnix JSON -> efm via jq (also used by terraform validate)\n    marksman\n    yaml-language-server\n    ruff\n    pyright\n    gopls\n    rust-analyzer\n    clang-tools\n    shellcheck\n    shfmt\n    # qmlls/qmllint/qmlformat for QML (config/nvim/after/lsp/qmlls.lua).\n    qt6.qtdeclarative\n  ];\n\n  # qmlls runs with `-E`, i.e. it reads QML_IMPORT_PATH. The store binary does\n  # not infer its own QML prefix, so qtdeclarative is explicit.\n  qmlImportPath = \"${qt6.qtdeclarative}/lib/qt-6/qml\";\n}\nEOF\ncat > packages/nvim.nix <<'EOF'\n# packages/nvim.nix -- config/nvim as a standalone `nix run` / `nix shell`\n#\n# config/nvim is a full vim.pack tree: core/pack.lua discovers specs under\n# stdpath('config')/lua/..., im/backends scans stdpath('config'), and vim.pack\n# reads/writes stdpath('config')/nvim-pack-lock.json. So the wrapper gives it\n# a real stdpath('config') under an isolated NVIM_APPNAME, populated with\n# symlinks to the store copy except for a writable lockfile. Plugins still\n# install/build on first launch via vim.pack, into the isolated data dir.\n{\n  lib,\n  writeShellApplication,\n  neovimNightly,\n  coreutils,\n  callPackage,\n  ...\n}: let\n  deps = callPackage ./_nvim-deps.nix {};\n  config = ../config/nvim;\n  appName = \"nvim-magi\";\n  entries = builtins.attrNames (builtins.readDir config);\n  links =\n    lib.concatStringsSep \"\\n\" (\n      map (\n        name: ''\n          ln -sfn ${lib.escapeShellArg \"${config}/${name}\"} \"$config_root/${name}\"\n        ''\n      ) (lib.filter (name: name != \"nvim-pack-lock.json\") entries)\n    );\nin\n  (writeShellApplication {\n    name = \"nvim\";\n    runtimeInputs = deps.packages ++ [neovimNightly coreutils];\n    text = ''\n      export NVIM_APPNAME=${lib.escapeShellArg appName}\n      config_root=\"''${XDG_CONFIG_HOME:-$HOME/.config}/$NVIM_APPNAME\"\n      mkdir -p \"$config_root\"\n\n      ${links}\n\n      # Seed a writable lockfile from the package once; vim.pack owns it after\n      # that. The store copy is read-only, so copy it instead of linking it.\n      lockfile=\"$config_root/nvim-pack-lock.json\"\n      if [ ! -f \"$lockfile\" ]; then\n        cp ${lib.escapeShellArg \"${config}/nvim-pack-lock.json\"} \"$lockfile\"\n      fi\n      chmod u+w \"$lockfile\"\n\n      export QML_IMPORT_PATH=${lib.escapeShellArg deps.qmlImportPath}\n\n      exec ${lib.getExe neovimNightly} \"$@\"\n    '';\n  }) // {\n    passthru = {\n      inherit config appName deps;\n    };\n    meta = {\n      description = \"Neovim nightly with my config, isolated app dir, and toolchain\";\n      homepage = \"https://github.com/gersonfaneto/Magi\";\n      license = lib.licenses.mit;\n      mainProgram = \"nvim\";\n      platforms = [\"x86_64-linux\"];\n    };\n  }\nEOF"
}
```

(no output, exit code 0)

---

## Assistant

_Thinking:_

Now edit modules/editors/vim.nix, lib/nixos.nix, tests. Use edit.

**Tool: shell**

**Input:**
```json
{
  "command": "python3 - <<'PY'\nfrom pathlib import Path\np = Path('modules/editors/vim.nix')\ns = p.read_text()\ns = s.replace('''  neovimNightly = self.inputs.\"neovim-nightly\".packages.neovim;\nin {''', '''  neovimNightly = self.inputs.\"neovim-nightly\".packages.neovim;\n  deps = pkgs.callPackage ../../packages/_nvim-deps.nix {};\nin {''')\nstart = s.index('    user.packages = with pkgs; [')\nend = s.index('    ];', start) + len('    ];')\nnew = '''    user.packages =\n      [\n        neovimNightly\n        vim # fallback when nvim is unusable; config/vim/vimrc is Bekaboo/dot's .vimrc\n      ]\n      ++ deps.packages;'''\ns = s[:start] + new + s[end:]\ns = s.replace('''    # config/nvim/lua/minimal/core/opts.lua gates its nerd-font icon set on\n    # this being present; any value counts, so \"1\" is just conventional.\n    #\n    # qmlls (config/nvim/after/lsp/qmlls.lua) runs with `-E`, i.e. it reads\n    # this variable for QML module dirs. The store binary does not infer its\n    # own QML prefix, so qtdeclarative is explicit.\n    environment.sessionVariables = mkMerge [\n      (mkIf cfg.nerdFonts {\n        NVIM_NF = \"1\";\n      })\n      {\n        QML_IMPORT_PATH = concatMapStringsSep \":\" (p: \"${p}/lib/qt-6/qml\") [\n          pkgs.qt6.qtdeclarative\n        ];\n      }\n    ];''', '''    # config/nvim/lua/minimal/core/opts.lua gates its nerd-font icon set on\n    # this being present; any value counts, so \"1\" is just conventional.\n    #\n    # qmlls (config/nvim/after/lsp/qmlls.lua) runs with `-E`, i.e. it reads\n    # this variable for QML module dirs. The store binary does not infer its\n    # own QML prefix, so qtdeclarative is explicit.\n    environment.sessionVariables = mkMerge [\n      (mkIf cfg.nerdFonts {\n        NVIM_NF = \"1\";\n      })\n      {\n        QML_IMPORT_PATH = deps.qmlImportPath;\n      }\n    ];''')\np.write_text(s)\n\np = Path('lib/nixos.nix')\ns = p.read_text()\nold = '''      devShells = bySystem (system: withPkgs system {} devShells);\n      packages = bySystem (system: withPkgs system {} packages);'''\nnew = '''      devShells = bySystem (system: withPkgs system {} devShells);\n      # The standalone config/nvim wrapper needs the same 0.13+ nightly as the\n      # NixOS module (vim.pack + latest APIs).\n      packages = bySystem (\n        system:\n          withPkgs system {\n            neovimNightly = self.inputs.\"neovim-nightly\".packages.${system}.neovim;\n          } packages\n      );'''\nassert old in s\ns = s.replace(old, new)\np.write_text(s)\nPY\ncat modules/editors/vim.nix | sed -n '1,140p'; echo ===; sed -n '175,205p' lib/nixos.nix"
}
```

## modules/editor/vim.nix
#
# (neo)vim is my go-to editor. I am a vimmer at heart, after all.
{
  self,
  lib,
  config,
  pkgs,
  ...
}:
with lib;
with self.lib; let
  cfg = config.modules.editors.vim;
  # Nightly (0.13+) for config/nvim's vim.pack + latest APIs. Taken as a
  # package, not the input's overlay, which can mismatch the bundled
  # tree-sitter vendor hash. Taken unwrapped, not run through
  # wrapNeovimUnstable: the wrapper exports VIMINIT pointing at its generated
  # init, and a set VIMINIT makes nvim skip ~/.config/nvim/init.lua entirely
  # ($MYVIMRC stays empty, only plugin//after/ dirs still load).
  neovimNightly = self.inputs."neovim-nightly".packages.neovim;
  deps = pkgs.callPackage ../../packages/_nvim-deps.nix {};
in {
  options.modules.editors.vim = {
    enable = mkBoolOpt false;
    nerdFonts = mkOpt' types.bool false ''
      Enable nerd-font icons in nvim. Sets $NVIM_NF, which
      config/nvim/lua/minimal/core/opts.lua reads at startup (any value
      enables it; the terminal must also render a nerd font).
    '';
  };

  config = mkIf cfg.enable {
    user.packages =
      [
        neovimNightly
        vim # fallback when nvim is unusable; config/vim/vimrc is Bekaboo/dot's .vimrc
      ]
      ++ deps.packages;

    # Symlink the whole config/nvim tree out of $XDG_CONFIG_HOME/nvim so edits
    # take effect without a rebuild. Nyx uses native vim.pack with
    # stdpath('config')/lua/... spec discovery, so a single-file init.lua shim
    # would break spec collection -- the full tree must be on stdpath.
    home.configLink."nvim" = "${config.magi.configDir}/nvim";

    # ShellCheck reads $XDG_CONFIG_HOME/shellcheckrc (or ~/.shellcheckrc); the
    # shellcheck LSP above and plain CLI use share it.
    home.configLink."shellcheckrc" = "${config.magi.configDir}/shellcheckrc";

    # Plain vim's fallback config (Bekaboo/dot's .vimrc), snapshotted into the
    # store. Interactive shells still alias vim -> nvim below.
    home.file.".vimrc".source = "${self.configDir}/vim/vimrc";

    # The ink colorscheme is rendered from the active palette into nvim's site
    # dir; it is never written into the checkout. config/nvim/colors/default.lua
    # stays as the plain fallback for a bare nvim.
    modules.wm.theme.files.nvim = {
      input_path = "${config.magi.configDir}/theme/ink.template.lua";
      output_path = "${config.home.dataDir}/nvim/site/colors/ink.lua";
    };

    environment.shellAliases = {
      vim = "nvim";
      v = "nvim";
    };

    # config/nvim/lua/minimal/core/opts.lua gates its nerd-font icon set on
    # this being present; any value counts, so "1" is just conventional.
    #
    # qmlls (config/nvim/after/lsp/qmlls.lua) runs with `-E`, i.e. it reads
    # this variable for QML module dirs. The store binary does not infer its
    # own QML prefix, so qtdeclarative is explicit.
    environment.sessionVariables = mkMerge [
      (mkIf cfg.nerdFonts {
        NVIM_NF = "1";
      })
      {
        QML_IMPORT_PATH = deps.qmlImportPath;
      }
    ];
  };
}
===
      # tests need this flake's inputs
      checks = bySystem (
        system:
          (withPkgs system {flake = self;} checks)
          // optionalAttrs (treefmt != null) {
            formatting = (treefmtEval system).config.build.check self;
          }
      );
      devShells = bySystem (system: withPkgs system {} devShells);
      # The standalone config/nvim wrapper needs the same 0.13+ nightly as the
      # NixOS module (vim.pack + latest APIs).
      packages = bySystem (
        system:
          withPkgs system {
            neovimNightly = self.inputs."neovim-nightly".packages.${system}.neovim;
          } packages
      );
      formatter =
        if treefmt == null
        then {}
        else bySystem (system: (treefmtEval system).config.build.wrapper);
    };
  in
    (removeAttrs flake [
      "apps"
      "checks"
      "devShells"
      "hosts"
      "modules"
      "packages"
      "systems"


---

## Assistant

_Thinking:_

Check `withPkgs` filter platforms: packages/nvim.nix meta.platforms x86_64-linux; okay. `self.inputs."neovim-nightly"` exists; yes.

Potential bug in `_nvim-deps.nix`: `luaPackages.luacheck` vs module old had `luaPackages.luacheck`; good. `python3.withPackages (ps: [ps.pynvim])` — helper function arg `python3` points to pkgs.python3. Good. But `stylua` maybe `stylua` top-level; yes.

Now tests. Add new test file maybe `test/nixos/packages/nvim.nix`; directory `packages` new. Test that package exists, mainProgram, appName, config path suffix. Also test wrapper dependency closure? Could inspect `pkg.passthru.deps.packages` names to ensure runtime deps same? Since helper shared with module and module test already checks coverage. Could assert package deps include core like git, fzf, cargo, qt path nonempty. And module test perhaps assert shared helper stable? Maybe update editors-vim test to check `QML_IMPORT_PATH` still? Existing doesn't. Not necessary.

Let's write test:
```
# test/nixos/packages/nvim.nix --- tests for packages/nvim.nix
{ flake, lib, system, ... }:
with lib; let
  pkg = flake.packages.${system}.nvim;
  deps = pkg.passthru.deps.packages;
  names = map (p: toLower (p.pname or p.name or "")) deps;
  has = name: any (n: n == name || hasPrefix "${name}-" n) names;
in {
  testNvimPackageIsRunnable = {
    expr = {
      mainProgram = pkg.meta.mainProgram or null;
      platforms = pkg.meta.platforms or [];
      isDrv = pkg.type == "derivation";
    };
    expected = { mainProgram = "nvim"; platforms = ["x86_64-linux"]; isDrv = true; };
  };
  testNvimPackageIsolatedConfig = {
    expr = {
      appName = pkg.passthru.appName;
      configIsNvim = hasSuffix "/config/nvim" (toString pkg.passthru.config);
    };
    expected = { appName = "nvim-magi"; configIsNvim = true; };
  };
  testNvimPackageShipsRuntimeToolchain = {
    expr = map has [ "git" "fd" "ripgrep" "fzf" "gcc" "tree-sitter" "gnumake" "cargo" "rustc" "nodejs" "stylua" "lua-language-server" "nixd" "qtdeclarative" ];
    expected = map (_: true) (range 1 14);
  };
}
```
Wait `qt6.qtdeclarative` pname maybe "qtdeclarative" or "qt6-qtdeclarative"? prefix matching `qtdeclarative-` or exact; name likely "qtdeclarative-6.x" maybe pname "qtdeclarative"; has lower works. `python3.withPackages` pname maybe "python3-3.x-env"; not tested. `"tree-sitter"` pname maybe "tree-sitter" yes. `lua-language-server` maybe name "lua-language-server"; yes.
But test harness `mkSuite` passes testLib attrset with `flake, lib, pkgs, system`; test file destructures `flake, lib, system, ...`; good. `pkg.passthru` attrset exists due `// { passthru = ...}`? In derivation attrset `passthru` gets merged by mkDerivation/writeTextFile? `writeShellApplication` returns derivation with `.passthru` maybe merging via override; using `//` sets top-level attr; yes `pkg.passthru` exists. Test `pkg.type` maybe derivation attr has type = "derivation"; yes.

But is `flake.packages.${system}` accessible? flake in testLib = original flake self passed from checks extraArg `flake = self;` where self in mkFlake is flake outputs including packages. Existing editors-vim test uses `flake.inputs...` and `flake.packages` maybe not; should work. Wait in mkFlake `self` parameter is flake's `self` (outputs attrset) which includes packages final. Good.

Could avoid exposing deps in passthru (maybe causes recursive reference? packages/nvim.nix `deps` includes python env etc fine). Exposing `deps` in passthru not an issue. Maybe flake check formatting? Test file Nix formatting must use alejandra style; our Python-written Nix formatting might differ. We don't have nixfmt installed? Let's see `command -v alejandra nixfmt treefmt stylua`.

**Tool: shell**

**Input:**
```json
{
  "command": "command -v alejandra || true; command -v nixfmt || true; command -v treefmt || true; command -v stylua || true; command -v shellcheck || true; command -v shfmt || true"
}
```

/home/gerson/.cargo/bin/stylua


**Tool: shell**

**Input:**
```json
{
  "command": "mkdir -p test/nixos/packages && cat > test/nixos/packages/nvim.nix <<'EOF'\n# test/nixos/packages/nvim.nix --- tests for packages/nvim.nix\n#\n# The package is the standalone `nix run`/`nix shell` face of config/nvim.\n# Pin its shape, isolated config identity, and shared runtime toolchain without\n# building the (large) wrapper closure.\n{\n  flake,\n  lib,\n  system,\n  ...\n}:\nwith lib; let\n  pkg = flake.packages.${system}.nvim;\n  deps = pkg.passthru.deps.packages;\n  names = map (p: toLower (p.pname or p.name or \"\")) deps;\n  has = name: any (n: n == name || hasPrefix \"${name}-\" n) names;\nin {\n  testNvimPackageIsRunnable = {\n    expr = {\n      mainProgram = pkg.meta.mainProgram or null;\n      platforms = pkg.meta.platforms or [];\n      isDrv = pkg.type == \"derivation\";\n    };\n    expected = {\n      mainProgram = \"nvim\";\n      platforms = [\"x86_64-linux\"];\n      isDrv = true;\n    };\n  };\n\n  testNvimPackageUsesIsolatedConfig = {\n    expr = {\n      appName = pkg.passthru.appName;\n      configIsNvim = hasSuffix \"/config/nvim\" (toString pkg.passthru.config);\n    };\n    expected = {\n      appName = \"nvim-magi\";\n      configIsNvim = true;\n    };\n  };\n\n  testNvimPackageShipsRuntimeToolchain = {\n    expr = map has [\n      \"git\"\n      \"fd\"\n      \"ripgrep\"\n      \"fzf\"\n      \"gcc\"\n      \"tree-sitter\"\n      \"gnumake\"\n      \"cargo\"\n      \"rustc\"\n      \"nodejs\"\n      \"stylua\"\n      \"lua-language-server\"\n      \"nixd\"\n      \"qtdeclarative\"\n    ];\n    expected = map (_: true) (range 1 14);\n  };\n}\nEOF\nsed -n '1,240p' packages/nvim.nix; echo ===; sed -n '1,220p' packages/_nvim-deps.nix; echo ===; cat test/nixos/packages/nvim.nix"
}
```

# packages/nvim.nix -- config/nvim as a standalone `nix run` / `nix shell`
#
# config/nvim is a full vim.pack tree: core/pack.lua discovers specs under
# stdpath('config')/lua/..., im/backends scans stdpath('config'), and vim.pack
# reads/writes stdpath('config')/nvim-pack-lock.json. So the wrapper gives it
# a real stdpath('config') under an isolated NVIM_APPNAME, populated with
# symlinks to the store copy except for a writable lockfile. Plugins still
# install/build on first launch via vim.pack, into the isolated data dir.
{
  lib,
  writeShellApplication,
  neovimNightly,
  coreutils,
  callPackage,
  ...
}: let
  deps = callPackage ./_nvim-deps.nix {};
  config = ../config/nvim;
  appName = "nvim-magi";
  entries = builtins.attrNames (builtins.readDir config);
  links =
    lib.concatStringsSep "\n" (
      map (
        name: ''
          ln -sfn ${lib.escapeShellArg "${config}/${name}"} "$config_root/${name}"
        ''
      ) (lib.filter (name: name != "nvim-pack-lock.json") entries)
    );
in
  (writeShellApplication {
    name = "nvim";
    runtimeInputs = deps.packages ++ [neovimNightly coreutils];
    text = ''
      export NVIM_APPNAME=${lib.escapeShellArg appName}
      config_root="''${XDG_CONFIG_HOME:-$HOME/.config}/$NVIM_APPNAME"
      mkdir -p "$config_root"

      ${links}

      # Seed a writable lockfile from the package once; vim.pack owns it after
      # that. The store copy is read-only, so copy it instead of linking it.
      lockfile="$config_root/nvim-pack-lock.json"
      if [ ! -f "$lockfile" ]; then
        cp ${lib.escapeShellArg "${config}/nvim-pack-lock.json"} "$lockfile"
      fi
      chmod u+w "$lockfile"

      export QML_IMPORT_PATH=${lib.escapeShellArg deps.qmlImportPath}

      exec ${lib.getExe neovimNightly} "$@"
    '';
  }) // {
    passthru = {
      inherit config appName deps;
    };
    meta = {
      description = "Neovim nightly with my config, isolated app dir, and toolchain";
      homepage = "https://github.com/gersonfaneto/Magi";
      license = lib.licenses.mit;
      mainProgram = "nvim";
      platforms = ["x86_64-linux"];
    };
  }
===
# packages/_nvim-deps.nix -- packages config/nvim expects on PATH
#
# Shared by packages/nvim.nix (the standalone `nix run`/`nix shell` wrapper)
# and modules/editors/vim.nix (Magi workstations), so the two sets can't drift.
{
  editorconfig-core-c,
  git,
  fd,
  ripgrep,
  fzf,
  gcc,
  tree-sitter,
  xclip,
  imagemagick,
  ghostscript,
  gnumake,
  cargo,
  rustc,
  nodejs,
  python3,
  luaPackages,
  stylua,
  bash-language-server,
  lua-language-server,
  efm-langserver,
  nil,
  nixd,
  alejandra,
  nixfmt,
  statix,
  deadnix,
  jq,
  marksman,
  yaml-language-server,
  ruff,
  pyright,
  gopls,
  rust-analyzer,
  clang-tools,
  shellcheck,
  shfmt,
  qt6,
  ...
}: {
  packages = [
    editorconfig-core-c

    ## Finder / core (fzf-lua hard-errors without fzf; fd/rg fall back to find/grep)
    git
    fd
    ripgrep
    fzf

    ## For nvim-treesitter (grammars compile on demand via :TSInstall)
    gcc
    tree-sitter

    ## Clipboard provider (stock pkgs.neovim's wrapper supplies this; the
    ## unwrapped nightly needs it on PATH for unnamedplus to work)
    xclip

    ## Image previews (image.nvim's SIXEL backend; ghostscript renders PDFs)
    imagemagick
    ghostscript

    ## Plugin build toolchains (blink.cmp, LuaSnip, markdown-preview, molten)
    gnumake
    cargo
    rustc
    nodejs
    # Pynvim is used by config/nvim's Python helpers (`shlex.split()` etc.).
    (python3.withPackages (ps: [ps.pynvim]))

    ## Config lint (config/nvim/Makefile)
    luaPackages.luacheck
    stylua

    ## Language servers, linters and formatters (curated subset of
    ## config/nvim/after/lsp; the rest resolve from PATH when installed)
    bash-language-server
    lua-language-server
    efm-langserver
    nil
    nixd
    alejandra
    # nixd formats Nix with this (config/nvim/after/lsp/nixd.lua); alejandra
    # is what `nix fmt` (treefmt) uses.
    nixfmt
    statix
    deadnix
    jq # deadnix JSON -> efm via jq (also used by terraform validate)
    marksman
    yaml-language-server
    ruff
    pyright
    gopls
    rust-analyzer
    clang-tools
    shellcheck
    shfmt
    # qmlls/qmllint/qmlformat for QML (config/nvim/after/lsp/qmlls.lua).
    qt6.qtdeclarative
  ];

  # qmlls runs with `-E`, i.e. it reads QML_IMPORT_PATH. The store binary does
  # not infer its own QML prefix, so qtdeclarative is explicit.
  qmlImportPath = "${qt6.qtdeclarative}/lib/qt-6/qml";
}
===
# test/nixos/packages/nvim.nix --- tests for packages/nvim.nix
#
# The package is the standalone `nix run`/`nix shell` face of config/nvim.
# Pin its shape, isolated config identity, and shared runtime toolchain without
# building the (large) wrapper closure.
{
  flake,
  lib,
  system,
  ...
}:
with lib; let
  pkg = flake.packages.${system}.nvim;
  deps = pkg.passthru.deps.packages;
  names = map (p: toLower (p.pname or p.name or "")) deps;
  has = name: any (n: n == name || hasPrefix "${name}-" n) names;
in {
  testNvimPackageIsRunnable = {
    expr = {
      mainProgram = pkg.meta.mainProgram or null;
      platforms = pkg.meta.platforms or [];
      isDrv = pkg.type == "derivation";
    };
    expected = {
      mainProgram = "nvim";
      platforms = ["x86_64-linux"];
      isDrv = true;
    };
  };

  testNvimPackageUsesIsolatedConfig = {
    expr = {
      appName = pkg.passthru.appName;
      configIsNvim = hasSuffix "/config/nvim" (toString pkg.passthru.config);
    };
    expected = {
      appName = "nvim-magi";
      configIsNvim = true;
    };
  };

  testNvimPackageShipsRuntimeToolchain = {
    expr = map has [
      "git"
      "fd"
      "ripgrep"
      "fzf"
      "gcc"
      "tree-sitter"
      "gnumake"
      "cargo"
      "rustc"
      "nodejs"
      "stylua"
      "lua-language-server"
      "nixd"
      "qtdeclarative"
    ];
    expected = map (_: true) (range 1 14);
  };
}


---

## Assistant

_Thinking:_

Potential issue format Nix: alejandra style likely changes `lib.concatStringsSep` etc. We don't have alejandra; could install? no nix. Maybe cargo has alejandra? `cargo install` no network maybe. We can mimic alejandra style; code mostly standard. Need inspect existing style for `map (` multiline; alejandra formats certain. We'll try best. Could maybe apt no. There might be nixfmt binary somewhere? find? Not needed maybe CI checks; we should try `nix fmt` impossible. Could use `npx`? no. We can reason alejandra formatting.

Important logic issue: In `packages/nvim.nix`, `lib.getExe neovimNightly` is valid only if neovimNightly has meta.mainProgram? `lib.getExe` uses `meta.mainProgram` or pname; existing nixpkgs neovim package likely meta.mainProgram "nvim"; probably. Could use `${neovimNightly}/bin/nvim` safer. Existing module uses package direct; `lib.getExe` common. Fine.

Important: `writeShellApplication` runtimeInputs includes `neovimNightly`; when building shell script, writeShellApplication's `checkPhase` ShellCheck might complain about `exec ${lib.getExe neovimNightly}`? no. Does writeShellApplication's generated script check shell links? no.

But critical: writeShellApplication `runtimeInputs` expects derivations with `bin` path; `neovimNightly` maybe package output has bin/nvim; yes. `deps.packages` includes `python3.withPackages` etc. Good.

Critical: helper `_nvim-deps.nix` function args include `luaPackages`; callPackage from module and package both have `luaPackages` in pkgs autoArgs? Yes top-level `luaPackages` attr exists. Package `callPackage` is `pkgs.callPackage` via package file argument; yes. In module `pkgs.callPackage`. Good.

Question: `packages/nvim.nix` invoked via `pkgs.callPackage v ({self=...} // extraArgs)` where extraArgs includes `neovimNightly`. Function args include `neovimNightly`; provided. `callPackage` arg provided inside package file by callPackage autoArgs (as existing judge). Good.

Question: In `modules/editors/vim.nix`, `pkgs.callPackage ../../packages/_nvim-deps.nix {}` returns attrset with derivation values; fine. But module evaluation `deps.packages` includes derivation; `QML_IMPORT_PATH` string directly; test maybe expects path. Good.

Potential issue `home.configLink."nvim"` still links whole config out of live checkout; package config uses same tree but helper changes no module behavior except `user.packages` no longer has separate `python3` and `python3Packages.pynvim`; does test or anything check user packages? existing test only list. Scripts maybe expect `python3Packages.pynvim` package separately? NixOS user packages places python env's pynvim on profile; good.

Potential issue user package `python3.withPackages` may have pname maybe `python3-3.12.9-env`; test runtime closure `has` not check; okay.

Now we should maybe test wrapper shell script logic manually without Nix by simulating with local paths. We can extract expected generated script concept, run with fake neovim path? Could use `/usr/bin/nvim` and config path local? We can write a small temp script to simulate symlinks and lockfile to check startup with configured repo. Actually we can directly test config/nvim under appname `nvim-magi-test` using symlink setup as wrapper would do, with existing /usr/bin/nvim 0.13 (probably same nightly!). That validates standalone config boot (with NVIM_NO3RD=1). Good. Since /usr/bin/nvim 0.13.0 available. We can script setup temp XDG dirs, symlink entries, cp lock chmod, run `NVIM_NO3RD=1 XDG_CONFIG_HOME=... XDG_DATA_HOME=... /usr/bin/nvim --headless +qa` maybe. This tests symlink config dir works. Let's do after maybe.

But before, we can inspect Nix syntax by perhaps install nix? Not available and no network maybe. Could use `nixpkgs-fmt` absent. We can manually validate brackets.

One concern in `packages/nvim.nix`: `entries = builtins.attrNames (builtins.readDir config);` config is path `../config/nvim`; readDir works at eval time with path; yes returns all entries including hidden. `lib.concatStringsSep` map yields strings with newline; interpolation in text; fine.
But `linkEntries` creates line `ln -sfn '/nix/store/.../config/nvim/after' "$config_root/after"` etc. `writeShellApplication` uses `checkPhase` shellcheck; indentation trailing spaces? okay.
`writeShellApplication` maybe adds a warning about `config_root` assigned but not used before? used. `lockfile` used.
`QML_IMPORT_PATH` overwrites user's existing; maybe okay but could prepend. Existing module sets exact. Fine.
`config_root="$..."` uses `$HOME` potentially unset under `set -u`; if XDG_CONFIG_HOME set no expansion of fallback? Bash expands `${XDG_CONFIG_HOME:-$HOME/.config}`; if XDG_CONFIG_HOME set, does it evaluate `$HOME`? In bash parameter expansion of `:-` only expands word if needed; likely yes not evaluate if set? I think shell expands word only if var unset/null, so if XDG set and HOME unset no issue. Could use `${XDG_CONFIG_HOME:-"$HOME/.config"}`; current inside quotes fine. If both unset, error; okay.

One more: `config_root` might pre-exist with stale symlink to removed config entry; not cleaned. Could optionally remove dead symlinks? Not necessary. Old lockfile preserved. If package adds new file, symlink created. Good.

Now potential big issue: `nvim-pack-lock.json` at config root is copied from store; its entries contain `src` and `rev` correct. But `core/pack.lua` checks `not vim.uv.fs_stat(utils.pack.root())`; fresh data dir doesn't exist -> adds all specs at startup; vim.pack reads lockfile from config root, installs all plugins from lock rev, no prompt? Wait `lock_sync(confirm ~= false, specs)` called in lock_read with `opts.confirm` from first `vim.pack.add` call. `utils.pack.add` passes `{ load=..., }` without `confirm`, so M.add's opts default confirm=true; lock_read(opts.confirm) true -> `lock_sync(true, specs)` -> install_list(to_install, confirm=true) prompts user to install all plugins. That's normal behavior as on Magi. Good.

But first `vim.pack.add` call in core/pack.lua happens for start external specs; before that builtin specs only don't invoke vim.pack.add. Fine.

After install, vim.pack writes lockfile to config root writable copy -> success. Good.

Now need run shell simulation test. Let's create temp dirs and run `/usr/bin/nvim --headless` with generated script? We can emulate wrapper shell commands. Use /usr/bin/nvim from host; config init calls `vim._core.ui2.enable` maybe works in 0.13. Test with NVIM_NO3RD=1. Also check wrapper symlink array includes all entries.

**Tool: shell**

**Input:**
```json
{
  "command": "set -eu\nroot=$(mktemp -d /tmp/opencode/nvim-pkg-test.XXXXXX)\ncfg=\"$root/config/nvim-magi\"\nmkdir -p \"$cfg\" \"$root/data\" \"$root/state\" \"$root/cache\"\nfor entry in /home/gerson/Work/Personal/Magi/config/nvim/* /home/gerson/Work/Personal/Magi/config/nvim/.[!.]*; do\n  [ -e \"$entry\" ] || continue\n  name=$(basename \"$entry\")\n  [ \"$name\" = \"nvim-pack-lock.json\" ] && continue\n  ln -sfn \"$entry\" \"$cfg/$name\"\ndone\ncp /home/gerson/Work/Personal/Magi/config/nvim/nvim-pack-lock.json \"$cfg/nvim-pack-lock.json\"\nchmod u+w \"$cfg/nvim-pack-lock.json\"\nXDG_CONFIG_HOME=\"$root/config\" XDG_DATA_HOME=\"$root/data\" XDG_STATE_HOME=\"$root/state\" XDG_CACHE_HOME=\"$root/cache\" NVIM_APPNAME=nvim-magi NVIM_NO3RD=1 /usr/bin/nvim --headless +'lua print(vim.fn.stdpath(\"config\")); print(vim.fn.stdpath(\"data\"))' +qa\nfind \"$cfg\" -maxdepth 1 -printf '%f -> %l\\n' | sort | head -30\nrm -rf \"$root\""
}
```

/tmp/opencode/nvim-pkg-test.n2Fptj/config/nvim-magi
/tmp/opencode/nvim-pkg-test.n2Fptj/data/nvim-magi
after -> /home/gerson/Work/Personal/Magi/config/nvim/after
AGENTS.md -> /home/gerson/Work/Personal/Magi/config/nvim/AGENTS.md
autoload -> /home/gerson/Work/Personal/Magi/config/nvim/autoload
colors -> /home/gerson/Work/Personal/Magi/config/nvim/colors
compiler -> /home/gerson/Work/Personal/Magi/config/nvim/compiler
.editorconfig -> /home/gerson/Work/Personal/Magi/config/nvim/.editorconfig
indent -> /home/gerson/Work/Personal/Magi/config/nvim/indent
init.lua -> /home/gerson/Work/Personal/Magi/config/nvim/init.lua
.luacheckrc -> /home/gerson/Work/Personal/Magi/config/nvim/.luacheckrc
lua -> /home/gerson/Work/Personal/Magi/config/nvim/lua
.luarc.json -> /home/gerson/Work/Personal/Magi/config/nvim/.luarc.json
Makefile -> /home/gerson/Work/Personal/Magi/config/nvim/Makefile
nvim-magi -> 
nvim-pack-lock.json -> 
queries -> /home/gerson/Work/Personal/Magi/config/nvim/queries
README.md -> /home/gerson/Work/Personal/Magi/config/nvim/README.md
spell -> /home/gerson/Work/Personal/Magi/config/nvim/spell
.stylua.toml -> /home/gerson/Work/Personal/Magi/config/nvim/.stylua.toml
syntax -> /home/gerson/Work/Personal/Magi/config/nvim/syntax
tests -> /home/gerson/Work/Personal/Magi/config/nvim/tests


---

## Assistant

_Thinking:_

Output no errors; good.

Now need maybe test with actual vim.pack lock startup? Hard no network maybe but could test using local? Not needed.

Need verify formatting. We can check Nix syntax maybe using `nix-instantiate` absent. Could maybe use tree-sitter? no. We can inspect line lengths / alejandra style. Let's see existing style from files; likely fine. But maybe alejandra would format `lib.concatStringsSep` etc differently. Let's remember alejandra formatting rules:
- Function applications with long lists:
```
  links = lib.concatStringsSep "\n" (
    map (
      name: ''
        ln -sfn ...
      ''
    ) (lib.filter (name: name != "nvim-pack-lock.json") entries)
  );
```
Alejandra might format `map (` inside differently? Existing code uses examples. Search multi-line map in Nix files.

**Tool: shell**

**Input:**
```json
{
  "command": "grep -rn \"concatStringsSep\\|map (\" packages lib modules test | head -40; echo ===; grep -rn \"callPackage .*_nvim\\|withPkgs\\|neovimNightly\" packages lib modules test | head -60"
}
```

packages/nvim.nix:22:    lib.concatStringsSep "\n" (
packages/nvim.nix:23:      map (
modules/apps/term/foot.nix:16:      map (tone: "${name}-${tone}") (builtins.filter
modules/dev/php.nix:32:          ++ map (
modules/games/emulators.nix:165:  cores = unique (map (s: s.core) (filter (s: s.command == null) (attrValues cfg.systems)));
modules/games/emulators.nix:168:  standalones = map (e: emulators.${e}) (filter (e: emulators ? ${e}) used);
modules/games/emulators.nix:199:      cores = map (c: pkgs.libretro.${c}) (unique rCfg.cores);
modules/shell/scripts.nix:101:      map (name: nameValuePair ".local/bin/${name}" "${config.magi.configDir}/bin/${name}") scripts
modules/wm/default.nix:34:          modules.wm.{${concatStringsSep "," enabled}} can't be enabled without a
modules/wm/palette.nix:24:  keys = concatMap (name: map (tone: "${name}-${tone}") (tones name)) schemes;
modules/wm/palette.nix:37:      map (key: nameValuePair "magi/theme/palettes/${key}.json" "${palettes}/${key}.json") keys
modules/xdg.nix:172:        keyFilesStr = concatStringsSep " " keyFiles;
modules/magi.nix:35:    map (n: elemAt (splitHookName n) 1) (concatMap attrNames (attrValues cfg.hooks))
modules/magi.nix:206:      ++ map (n: "${config.home.dataDir}/magi/hooks.d/${n}.d") hookNames
test/nixos/modules/agenix.nix:53:      failed = map (a: a.message) (filter (a: !a.assertion) withSecrets.assertions);
test/nixos/modules/games/emulators.nix:35:  cores = map (s: s.core) (filter (s: s.command == null) (attrValues esde.systems));
test/nixos/modules/magi.nix:31:  failing = c: map (a: a.message) (filter (a: !a.assertion) c.assertions);
test/nixos/modules/wm/theme.nix:36:        map (p: dir + removePrefix c.magi.dir p) (
test/nixos/modules/wm/theme.nix:220:    expr = map (m: (theme m).magi.info.theme.fonts.terminal) [
test/nixos/modules/wm/theme.nix:284:        (name: map (mode: (fromTOML (readFile (toneFile name mode))).mode == mode) (tones name))
test/nixos/modules/wm/theme.nix:288:        (name: map (mode: c.home.stateLink ? "magi/theme/palettes/${name}-${mode}.json") (tones name))
test/nixos/modules/wm/theme.nix:293:      modes = map (_: true) (concatMap tones names);
test/nixos/modules/wm/theme.nix:294:      links = map (_: true) (concatMap tones names);
test/nixos/modules/editors-vim.nix:25:  names = map (p: toLower (p.pname or p.name or "")) on.user.packages;
test/nixos/modules/editors-vim.nix:92:    expected = map (_: true) (lib.range 1 30);
test/nixos/modules/editors-vim.nix:142:      differs = map (p: (p.version or "unknown") != pkgs.neovim.version) neovims;
test/nixos/packages/nvim.nix:15:  names = map (p: toLower (p.pname or p.name or "")) deps;
test/nixos/packages/nvim.nix:59:    expected = map (_: true) (range 1 14);
===
packages/nvim.nix:12:  neovimNightly,
packages/nvim.nix:17:  deps = callPackage ./_nvim-deps.nix {};
packages/nvim.nix:32:    runtimeInputs = deps.packages ++ [neovimNightly coreutils];
packages/nvim.nix:50:      exec ${lib.getExe neovimNightly} "$@"
lib/nixos.nix:158:    withPkgs = system: extraArgs: packageAttrs: let
lib/nixos.nix:178:          (withPkgs system {flake = self;} checks)
lib/nixos.nix:183:      devShells = bySystem (system: withPkgs system {} devShells);
lib/nixos.nix:188:          withPkgs system {
lib/nixos.nix:189:            neovimNightly = self.inputs."neovim-nightly".packages.${system}.neovim;
modules/editors/vim.nix:20:  neovimNightly = self.inputs."neovim-nightly".packages.neovim;
modules/editors/vim.nix:21:  deps = pkgs.callPackage ../../packages/_nvim-deps.nix {};
modules/editors/vim.nix:35:        neovimNightly


---

## Assistant

_Thinking:_

Need maybe format line in packages/nvim.nix text line length? Nix formatter doesn't wrap strings. Fine.

Potential problem: `writeShellApplication` only adds runtimeInputs to PATH? Let's verify known implementation: yes it writes:
```
export PATH="${lib.makeBinPath runtimeInputs}:$PATH"
```
and maybe runtimeEnv. Good.

Potential problem: package name attr from file `nvim.nix` => `packages.nvim`. Binary `bin/nvim`. `nix run .#nvim` find mainProgram. Good.

Potential problem: `nix shell .#nvim` package output is writeShellApplication script, but when running `nvim` in shell, wrapper script `PATH` prepends runtimeInputs; `exec /nix/store/.../neovim/bin/nvim`. Works.

Potential problem: wrapper `ln -sfn` from coreutils exists in runtimeInputs. `mkdir`, `cp`, `chmod` also coreutils. Good.

Could use `lib.getExe` requires `neovimNightly.meta.mainProgram` present; let's ensure nightly package maybe `neovim` package has mainProgram? Nixpkgs neovim has `meta.mainProgram = "nvim"` likely, but `lib.getExe` if missing fails eval. Safer use `${neovimNightly}/bin/nvim` to avoid eval error. Existing module doesn't use getExe. Use `${neovimNightly}/bin/nvim`. Let's change. Also passthru exposing deps attrset includes perhaps `packages` list; fine.

One issue in `_nvim-deps.nix`: module previously included both `python3` and `python3Packages.pynvim`; replacing with python env changes package list. In NixOS, user packages installed via home.packages? Let's inspect user.packages module semantics maybe list; python3.withPackages creates dev env but may not expose Python shared libs? Nvim provider runs `python3` executable from PATH; environment's python3 wrapper sets PYTHONPATH to pynvim; yes works. Good.

One potential test issue: `testNvimPackageShipsRuntimeToolchain` `names` uses p.pname or p.name; `qt6.qtdeclarative` pname might be "qtdeclarative" and name "qtdeclarative-6.9.2"; has matches exact; if pname = "qtdeclarative" has returns true via n == name. If pname = "qt6-qtdeclarative"? has checks hasPrefix "qtdeclarative-" not match "qt6-qtdeclarative"; but likely pname "qtdeclarative". Existing module tests don't check qtdeclarative. Could avoid brittle test for qtdeclarative; check `qmlImportPath` suffix instead. Better test `hasSuffix "/lib/qt-6/qml" pkg.passthru.deps.qmlImportPath` and remove qtdeclarative from names list. Also `stylua` binary package pname maybe "stylua"; lua-language-server pname "lua-language-server"; nixd pname "nixd". Should be okay. But maybe `tree-sitter` pname is "tree-sitter" yes. `luaPackages.luacheck` not tested. Let's adjust test to avoid qtdeclarative name risk. Also test maybe `python` not. Use 13 names and qml check separate? Could keep expected map range 1 13. Let's update.

Also `isDrv = pkg.type == "derivation"` attribute of derivation? Nix derivations have `type = "derivation"` yes. Fine.

Let's edit.

**Tool: shell**

**Input:**
```json
{
  "command": "python3 - <<'PY'\nfrom pathlib import Path\np = Path('packages/nvim.nix')\ns = p.read_text().replace('exec ${lib.getExe neovimNightly} \"$@\"', 'exec ${neovimNightly}/bin/nvim \"$@\"')\np.write_text(s)\np = Path('test/nixos/packages/nvim.nix')\ns = p.read_text()\ns = s.replace('''  testNvimPackageUsesIsolatedConfig = {\n    expr = {\n      appName = pkg.passthru.appName;\n      configIsNvim = hasSuffix \"/config/nvim\" (toString pkg.passthru.config);\n    };\n    expected = {\n      appName = \"nvim-magi\";\n      configIsNvim = true;\n    };\n  };''', '''  testNvimPackageUsesIsolatedConfig = {\n    expr = {\n      appName = pkg.passthru.appName;\n      configIsNvim = hasSuffix \"/config/nvim\" (toString pkg.passthru.config);\n      qmlPath = hasSuffix \"/lib/qt-6/qml\" pkg.passthru.deps.qmlImportPath;\n    };\n    expected = {\n      appName = \"nvim-magi\";\n      configIsNvim = true;\n      qmlPath = true;\n    };\n  };''')\ns = s.replace('''      \"nixd\"\n      \"qtdeclarative\"\n    ];\n    expected = map (_: true) (range 1 14);''', '''      \"nixd\"\n    ];\n    expected = map (_: true) (range 1 13);''')\np.write_text(s)\nPY\nsed -n '40,100p' test/nixos/packages/nvim.nix; grep -n \"exec\" packages/nvim.nix"
}
```

      qmlPath = true;
    };
  };

  testNvimPackageShipsRuntimeToolchain = {
    expr = map has [
      "git"
      "fd"
      "ripgrep"
      "fzf"
      "gcc"
      "tree-sitter"
      "gnumake"
      "cargo"
      "rustc"
      "nodejs"
      "stylua"
      "lua-language-server"
      "nixd"
    ];
    expected = map (_: true) (range 1 13);
  };
}
50:      exec ${neovimNightly}/bin/nvim "$@"


---

## Assistant

_Thinking:_

Need verify Nix syntax perhaps use `tree-sitter`? We could install/parse with Python? No parser maybe. Could use `nix` from somewhere? Not available. Could check if `/usr/bin/nix` no. We'll manually inspect.

Let's scrutinize `packages/nvim.nix` for Nix syntax and semantics:
```
{
  lib,
  writeShellApplication,
  neovimNightly,
  coreutils,
  callPackage,
  ...
}: let
...
in
  (writeShellApplication {
...
  }) // {
...
  }
```
Valid. `deps = callPackage ./_nvim-deps.nix {};` callPackage auto arg available; same pattern as packages/judge.nix. Good.
`entries = builtins.attrNames (builtins.readDir config);` config path relative; okay.
`links = lib.concatStringsSep "\n" (map (name: ''...'') (lib.filter (name: name != "nvim-pack-lock.json") entries));` valid.
Inside text, `${links}` interpolation; fine.
`lib.escapeShellArg` returns e.g. `'/home/gerson/.../after'`; interpolation okay. `config_root` variable in single quotes path target, `"$config_root/..."` shell; fine.
`cp ${lib.escapeShellArg ...}` etc.
`export QML_IMPORT_PATH=${lib.escapeShellArg deps.qmlImportPath}` -> `export QML_IMPORT_PATH='/nix/store/.../lib/qt-6/qml'` valid.
`exec ${neovimNightly}/bin/nvim "$@"` if neovimNightly path store safe; interpolation produces `/nix/store/.../bin/nvim`; valid.
`writeShellApplication` returns derivation; `// { passthru = ...; meta = ...; }` maybe loses `meta` from writeShellApplication? fine. Does `writeShellApplication` return an attrset with `passthru`? `//` overrides with our attrset; fine. Does Nix derivation after `//` keep `type = "derivation"`? `//` copies all attrs including type and drvPath? In Nix, `derivation` returns an attrset with `type = "derivation"`, `outPath`, etc.; `//` returns a new attrset with same; yes as existing psxtract uses. Good.

One concern: `writeShellApplication`'s `runtimeInputs` expects list of packages; our `deps.packages` includes `python3.withPackages` (a derivation with bin/python3), okay. `neovimNightly` maybe `neovim` derivation; okay. `coreutils`; okay.
`writeShellApplication` shellcheck during build will check our script. Does shellcheck complain about `export QML_IMPORT_PATH='/nix/...'`? No. `cp '/nix/...' "$lockfile"` no. `ln -sfn '/nix/...' "$config_root/foo"` no. `chmod u+w` no. `exec '/nix/.../bin/nvim' "$@"` no. Maybe SC2154 for `config_root`? assigned before. `NVIM_APPNAME` export; okay. `lockfile` assigned. No unquoted variables? `${lib.escapeShellArg}` paths quoted single. `exec path` safe maybe no warning. `mkdir -p "$config_root"` quoted. Good.
`writeShellApplication` default bashOptions includes `nounset`, `errexit`, `pipefail`. In generated script:
```
export NVIM_APPNAME='nvim-magi'
config_root="${XDG_CONFIG_HOME:-$HOME/.config}/$NVIM_APPNAME"
```
If HOME unset and XDG_CONFIG_HOME set? `set -u` may still evaluate $HOME inside parameter expansion? Let's check bash behavior: `unset HOME; XDG_CONFIG_HOME=/x; echo "${XDG_CONFIG_HOME:-$HOME/.config}"` with set -u -> does it error? I think bash expands word only if needed but with nounset maybe still not; test quickly. Not necessary likely HOME always set. Could write safer:
```
config_home=${XDG_CONFIG_HOME:-${HOME:-}/.config}
config_root="$config_home/$NVIM_APPNAME"
```
No need.

One important issue: `lib.filter` in Nix `lib.filter` value is boolean; okay.
`builtins.readDir config` returns entries of path including `.`? no; only children. Good.

Now `lib/nixos.nix` formatting: we modified packages block with multi-line `withPkgs system { ... } packages`; should be valid. `self.inputs."neovim-nightly".packages.${system}.neovim` raw input packages; test existing uses same expression with flake inputs. Good.
But wait `self` in `lib/nixos.nix` is the flake *outputs* attrset but `self.inputs`? Earlier yes; test `flake.inputs` passes. In `mkFlake` argument `self` is flake outputs? Let's re-evaluate: flake.nix `outputs = inputs: with ...; mkFlake inputs { ... }`. So mkFlake receives `inputs` (the flake inputs attrset from Nix). Nix flake `inputs` attrset passed to `outputs` contains `self` as an attribute? Actually in flake outputs, Nix passes an attrset containing all inputs, plus `self`? Hmm when you write `outputs = { self, nixpkgs, ... }: ...`, yes `self` is passed. So `inputs.self` is the flake's own outputs? Wait in flake.nix they wrote `outputs = inputs:` not destructuring, and then `mkFlake inputs`. In lib/nixos.nix `mkFlake = { self, nixpkgs ? self.inputs.nixpkgs, ... } @ inputs:` destructures `self` from `inputs` attrset, so `inputs.self` is likely flake's own outputs object? Actually Nix passes `self` as the flake's output attrset (or recursive attribute set) so self.inputs? In flake outputs, `self` attrset has `inputs`? The self passed to outputs output function has attrs `inputs` maybe? Existing code uses `self.inputs."neovim-nightly"` all over and works. So in lib/nixos.nix `self` = self flake; `self.inputs` = inputs. Good.

Now `modules/editors/vim.nix`: changed `user.packages` to list ++ deps.packages. Is `modules.editors.vim` module expected `user.packages` list contains `with pkgs;` not needing pkgs? Good. But `deps = pkgs.callPackage ../../packages/_nvim-deps.nix {};` at module top let; pkgs available function arg. Good. Potential concern `_nvim-deps.nix` has arguments only package names, but module's `pkgs.callPackage` autoArgs includes `qt6` and `luaPackages`; yes. `pkgs.callPackage` may not include `luaPackages`? It does; top-level pkgs attrset has luaPackages. Good.

Do we need update comment in module `user.packages` mention shared deps? Optional. Maybe update comments in module about dependency list now helper; existing block comments moved to helper; module simply list. Fine.

Could test module helper packages list includes all test names with a quick script? We can inspect package attr names maybe no Nix. But list manually matches old plus python env. Compare old list vs helper:
Old:
editorconfig-core-c, neovimNightly, vim,
git, fd, ripgrep, fzf,
gcc, tree-sitter,
xclip,
imagemagick, ghostscript,
gnumake, cargo, rustc, nodejs, python3, python3Packages.pynvim,
luaPackages.luacheck, stylua,
bash-language-server, lua-language-server, efm-langserver, nil, nixd, alejandra, nixfmt, statix, deadnix, jq, marksman, yaml-language-server, ruff, pyright, gopls, rust-analyzer, clang-tools, shellcheck, shfmt, qt6.qtdeclarative.
Helper includes all except python3 replaced env; neovim/vim added separately; yes.

Potential package test `pkg.passthru.deps` maybe callPackage helper attr `deps` includes `packages` + `qmlImportPath`; yes.
Potential `pkg.meta.platforms` expected list; override our meta platforms `["x86_64-linux"]`; yes.
Potential `pkg.type` of `(writeShellApplication {...}) // {...}`: in Nix, `//` results attrset with `type = "derivation"`? Let's verify Nix derivation attrs: A derivation returns attrset with `type = "derivation"`, `name`, `drvPath`, `outPath`, `outputName`, `meta` maybe. `//` preserves all; yes.

Could maybe not add test because cannot verify eval; but it's good. However if `flake.packages.${system}.nvim` evaluation fails due test? We need ensure no errors. Let's consider `packages/nvim.nix` using `lib.escapeShellArg` in `''` string: `lib.escapeShellArg` exists in nixpkgs lib? Yes `lib.escapeShellArg`. It outputs `'...'` with embedded `'` escaping; store path no quote. Good.
`builtins.readDir config` returns entries; `entries` includes hidden dotfiles; `lib.filter` uses `name != "nvim-pack-lock.json"`; okay.
`links` includes newline after each line; shellcheck? multiple `ln` commands; fine.

One concern about `writeShellApplication` with `runtimeInputs`: Does it *not* include `coreutils` by default? We pass coreutils. Does `writeShellApplication` itself require `coreutils` and `shellcheck` in nativeBuildInputs? It adds automatically. Good.

One concern user asked "using nix run or nix shell" maybe they want also `nix shell` to include `nvim` with config and maybe package output name `nvim`. Done.

Maybe add README/AGENTS mention? Not explicitly necessary but maybe useful. AGENTS says README stub; no. Could add comment in `flake.nix`? Not needed. Maybe magi `help` no package list. No.

Need run stylua/lua? No Lua changed. Nix formatting we can't run. Could maybe check shell script syntax by generating script with bash manually? We can simulate Nix interpolation replacing `${...}` maybe easier write equivalent shell script and `bash -n`; but our script syntax straightforward. We can run `bash -n` on a sample. Let's ensure `writeShellApplication` text contains `''${...}` for bash variable braces. In Nix indented string, `''${XDG_CONFIG_HOME:-$HOME/.config}` produces literal `${XDG_CONFIG_HOME:-$HOME/.config}` (escaped `''` before `${`). Yes. In script:
```
config_root="''${XDG_CONFIG_HOME:-$HOME/.config}/$NVIM_APPNAME"
```
Nix interprets `''${` escape to `${`; correct. Any other `${...}` meant Nix interpolation: `${links}`, `${lib.escapeShellArg ...}`, `${neovimNightly}`, `${config_root}`? Wait `"$config_root/${name}"` in generated Nix string: `name` is Nix variable; `$config_root` shell variable. In Nix indented string, `${name}`? In our code line:
```
ln -sfn ${lib.escapeShellArg "${config}/${name}"} "$config_root/${name}"
```
The second `"$config_root/${name}"`: `$config_root` is literal (Nix doesn't interpret `$config_root` without brace? Nix indented string only interpolates `${`, so `$config_root` stays) and `${name}` interpolated by Nix to actual filename! Wait yes `"$config_root/${name}"` uses `${name}` Nix interpolation, good, producing `"$config_root/after"`. Good.
In script text `lockfile="$config_root/nvim-pack-lock.json"` literal `$config_root` no braces; Nix leaves.
`export QML_IMPORT_PATH=${...}` good.
`exec ${neovimNightly}/bin/nvim "$@"` Nix interpolates derivation path; good.
`cp ${lib.escapeShellArg "${config}/nvim-pack-lock.json"}` nested Nix interpolation inside string? `lib.escapeShellArg (toString ...)`? `"${config}/nvim-pack-lock.json"` Nix string interpolation of path config yields store path string; okay. `lib.escapeShellArg "..."` call in `${...}`; fine.
`lib.escapeShellArg appName` gives `'nvim-magi'`; fine.

Wait Nix path interpolation `"${config}/${name}"` when `config` is a path `../config/nvim`: Nix string interpolation of path forces copy to store and coerces path string; yes. Works.
`builtins.readDir config` dep path; okay.

One concern: We used `lib.escapeShellArg` inside `''` indented string; Nix `''` interpolation still `${...}`. `lib.escapeShellArg` returns string with single quotes; shell understands. Good.

Potential issue in `packages/nvim.nix` `links` list includes `entries` top-level `tests` directory; symlinking tests okay. It also includes `.luacheckrc` etc. Good.

Maybe `writeShellApplication` script's PATH includes runtimeInputs, but `coreutils` package already in deps? no duplicate okay. It prepends all bin paths; wrapper output's own bin in PATH later; exec absolute.

Would `nix shell .#nvim` put `vim` alias? no; only nvim. User can still run nvim. Good.

Could there be a conflict with Nix flake package name `nvim` and nixpkgs package? No self.packages has nvim; `nix run .#nvim` works. `nix shell .#nvim` from flake reference works. Maybe also `nix run` without attr? Flake has no default package; user said using nix run likely `nix run .#nvim`. Could add `packages.default`? Not requested; maybe they expect `nix run .`? Wording "Wrap config/nvim in a way I can run it from any setup using 'nix run' or 'nix shell'." Could interpret `nix run .#nvim` or maybe `nix run .#nvim-config`. Should we expose default app/package? Flake currently has `apps.install` only and no packages.default. Setting `packages.default = packages.nvim` could be nice? But might interfere with repo conventions. Usually `nix run .#nvim`. Could maybe add `apps.nvim`? Not needed with mainProgram. `nix run .#nvim` finds package. `nix shell .#nvim` works.

Maybe add README note? No need but maybe mention in final how to invoke.

Could we test Nix with `nix` unavailable; maybe there is `nix` in `/run/current-system/sw/bin` not PATH? find returned none. So state unable to run checks. But we can run formatting on Nix? No formatter. Could use `git diff` inspect.

Let's check git diff.

**Tool: shell**

**Input:**
```json
{
  "command": "git diff --stat; git diff; git status --short"
}
```

 lib/nixos.nix           |  9 ++++++-
 modules/editors/vim.nix | 72 ++++++-------------------------------------------
 2 files changed, 16 insertions(+), 65 deletions(-)
diff --git a/lib/nixos.nix b/lib/nixos.nix
index 8b29159..815a230 100644
--- a/lib/nixos.nix
+++ b/lib/nixos.nix
@@ -181,7 +181,14 @@ with lib; rec {
           }
       );
       devShells = bySystem (system: withPkgs system {} devShells);
-      packages = bySystem (system: withPkgs system {} packages);
+      # The standalone config/nvim wrapper needs the same 0.13+ nightly as the
+      # NixOS module (vim.pack + latest APIs).
+      packages = bySystem (
+        system:
+          withPkgs system {
+            neovimNightly = self.inputs."neovim-nightly".packages.${system}.neovim;
+          } packages
+      );
       formatter =
         if treefmt == null
         then {}
diff --git a/modules/editors/vim.nix b/modules/editors/vim.nix
index f4ae93e..800578a 100644
--- a/modules/editors/vim.nix
+++ b/modules/editors/vim.nix
@@ -18,78 +18,24 @@ with self.lib; let
   # init, and a set VIMINIT makes nvim skip ~/.config/nvim/init.lua entirely
   # ($MYVIMRC stays empty, only plugin//after/ dirs still load).
   neovimNightly = self.inputs."neovim-nightly".packages.neovim;
+  deps = pkgs.callPackage ../../packages/_nvim-deps.nix {};
 in {
   options.modules.editors.vim = {
     enable = mkBoolOpt false;
     nerdFonts = mkOpt' types.bool false ''
       Enable nerd-font icons in nvim. Sets $NVIM_NF, which
       config/nvim/lua/minimal/core/opts.lua reads at startup (any value
       enables it; the terminal must also render a nerd font).
     '';
   };
 
   config = mkIf cfg.enable {
-    user.packages = with pkgs; [
-      editorconfig-core-c
-      neovimNightly
-      vim # fallback when nvim is unusable; config/vim/vimrc is Bekaboo/dot's .vimrc
-
-      ## Finder / core (fzf-lua hard-errors without fzf; fd/rg fall back to find/grep)
-      git
-      fd
-      ripgrep
-      fzf
-
-      ## For nvim-treesitter (grammars compile on demand via :TSInstall)
-      gcc
-      tree-sitter
-
-      ## Clipboard provider (stock pkgs.neovim's wrapper supplies this; the
-      ## unwrapped nightly needs it on PATH for unnamedplus to work)
-      xclip
-
-      ## Image previews (image.nvim's SIXEL backend; ghostscript renders PDFs)
-      imagemagick
-      ghostscript
-
-      ## Plugin build toolchains (blink.cmp, LuaSnip, markdown-preview, molten)
-      gnumake
-      cargo
-      rustc
-      nodejs
-      python3
-      python3Packages.pynvim
-
-      ## Config lint (config/nvim/Makefile)
-      luaPackages.luacheck
-      stylua
-
-      ## Language servers, linters and formatters (curated subset of
-      ## config/nvim/after/lsp; the rest resolve from PATH when installed)
-      bash-language-server
-      lua-language-server
-      efm-langserver
-      nil
-      nixd
-      alejandra
-      # nixd formats Nix with this (config/nvim/after/lsp/nixd.lua); alejandra
-      # is what `nix fmt` (treefmt) uses.
-      nixfmt
-      statix
-      deadnix
-      jq # deadnix JSON -> efm via jq (also used by terraform validate)
-      marksman
-      yaml-language-server
-      ruff
-      pyright
-      gopls
-      rust-analyzer
-      clang-tools
-      shellcheck
-      shfmt
-      # qmlls/qmllint/qmlformat for QML (config/nvim/after/lsp/qmlls.lua).
-      qt6.qtdeclarative
-    ];
+    user.packages =
+      [
+        neovimNightly
+        vim # fallback when nvim is unusable; config/vim/vimrc is Bekaboo/dot's .vimrc
+      ]
+      ++ deps.packages;
 
     # Symlink the whole config/nvim tree out of $XDG_CONFIG_HOME/nvim so edits
     # take effect without a rebuild. Nyx uses native vim.pack with
@@ -129,9 +75,7 @@ in {
         NVIM_NF = "1";
       })
       {
-        QML_IMPORT_PATH = concatMapStringsSep ":" (p: "${p}/lib/qt-6/qml") [
-          pkgs.qt6.qtdeclarative
-        ];
+        QML_IMPORT_PATH = deps.qmlImportPath;
       }
     ];
   };
## main...origin/main
 M lib/nixos.nix
 M modules/editors/vim.nix
?? packages/_nvim-deps.nix
?? packages/nvim.nix
?? test/nixos/packages/nvim.nix


---

## Assistant

_Thinking:_

One thought: `lib/nixos.nix` `withPkgs` is used for `devShells` and `checks`; passing `neovimNightly` only packages. But `packages/nvim.nix` takes `neovimNightly`, okay. However `checks` pass `flake`; tests `test/nixos/packages/nvim.nix` uses `flake.packages.${system}.nvim`. Fine.

But wait flake.nix has `packages = mapModules ./packages import;` and `mapModules` imports path file; `packages/nvim.nix` includes `../config/nvim` path. Nix flake source includes `config/nvim`; yes.

Potential issue `test/nixos/packages/nvim.nix`: test suite path `packages/nvim.nix` yields suite name `packages-nvim`; good. It uses `range` from lib? `with lib;` at top brings `range`; yes existing editors-vim uses `lib.range`; `range` in lib scope. Good.

Now think whether `writeShellApplication` checkPhase might fail because generated script has unused `config_root`? No; shellcheck doesn't flag unused vars generally (SC2034 might flag assigned but not used; config_root used). `links` each line etc.

One issue: `writeShellApplication` `checkPhase` may fail because `shellcheck` sees `export QML_IMPORT_PATH='/nix/store/.../lib/qt-6/qml'` etc no. But shellcheck may warn on `exec ${neovimNightly}/bin/nvim "$@"`: SC2086? No variable expansion; path literal. Good.
Potential shellcheck warning SC2016? no.

One issue: `ln -sfn` on symlink to directory behavior with `-n`: GNU coreutils `ln` accepted; coreutils package from Nix. Good.

Potential issue: when `config_root` symlinks exist and are read-only, `ln -sfn` replacing symlink works without touching target; parent config dir writable. Yes.

Potential issue: package config tree has hidden `.gitignore`? No. All entries okay. `AGENTS.md` symlink etc no issue.

Potential issue: existing `packages/nvim.nix` `passthru.deps` huge attrset; some Nix tooling may try to serialize? no.

Could avoid exposing deps and test names without passthru by importing helper in test? test has pkgs; could `pkgs.callPackage ../../packages/_nvim-deps.nix {}`; perhaps cleaner than passthru exposing internal. But no issue; exposing passthru okay. Maybe better test directly helper? Test package should pin package; passthru is fine. However `writeShellApplication` might already have `passthru` attr? no. Override okay.

One thing: package `nvim.nix` meta license mit; repo likely no license file? Check maybe not needed. Other packages set license. Could use `lib.licenses.mit`; okay. Maybe config is Bekaboo/dot fork license? Not important. Could omit license? Nix meta license optional; but okay.

We should maybe add module test for package helper shared list? Existing module test covers names; new package test covers names. Good.

Need maybe mention unable to run nix checks in final. But perhaps we can check Nix syntax somehow using `tree-sitter-nix` not installed; maybe Python package? Not. We can at least run `bash -n` for simulated script? Let's write equivalent with placeholders and bash -n. Not necessary but easy. Also use `stylua` no Lua changes. Let's test our wrapper logic with fake neovim using temp local script maybe we already simulation config. Could test full generated script by substituting values manually; but semantics already tested. Maybe test `bash -n` on script sections. Not essential.

Wait subtle problem: `writeShellApplication` uses `runtimeInputs` to create wrapper via `makeWrapper`? Actually `writeShellApplication` uses `writeTextFile` with `checkPhase = ''... shellcheck ...''` and generated text begins:
```
#! /nix/store/.../bin/bash
set -o errexit
set -o nounset
set -o pipefail
export PATH="/nix/store/.../bin:...":$PATH
```
Yes.

One more critical issue: `writeShellApplication` checks script with ShellCheck maybe `chmod u+w "$lockfile"` no issue. Good.

One concern about user requirement `nix shell`: They might expect `nix shell` with package `nvim` to run `nvim` using config. Our wrapper writes links into `~/.config/nvim-magi`. Good. But `nix shell .#nvim` may not automatically expose package name unless package attr matched; yes.

Could also add an app `apps.nvim`? Not needed. `nix run .#nvim` works via packages. `nix run github:.../Magi#nvim` works.

Would `nix flake check` fail due `packages/nvim.nix` package meta etc? No. But new test file maybe test suite assertion `pkg.passthru.deps.packages` requires forcing all deps attr? We map names, forcing all package names; okay. `pkg.type` forcing package derivation maybe evaluates wrapper including all deps; okay.
`testNvimPackageUsesIsolatedConfig` forcing `pkg.passthru.config` path; `toString pkg.passthru.config` yields store path copy? In Nix `toString path` returns path string `/nix/store/.../config/nvim` maybe ends `/config/nvim`; yes path interpolation copy not needed? `toString ../config/nvim` in Nix yields source path maybe `/nix/store/hash-nvim`? Wait path `/home/gerson/Work/Personal/Magi/config/nvim` when forced in flake evaluation gets copied to store as `/nix/store/<hash>-nvim`? Actually for flake source files, path `/nix/store/<flake-source>/config/nvim` already inside store; `toString` yields `/nix/store/<hash>-source/config/nvim`, ends `/config/nvim`. Good. If Nix normalizes path? yes in flake eval path is store path with config/nvim suffix. Existing module test checks `hasSuffix "/config/nvim" link`; similar works. Good.

Could test whether `pkg.passthru.config` maybe Nix has attr path not string; toString fine.

Now maybe we should ensure `nix fmt` formatting expected on our new files. Since treefmt uses alejandra, let's try approximate. Maybe alejandra would reformat `packages/nvim.nix` and `_nvim-deps.nix`? Existing style is alejandra. Let's see how alejandra formats function arg lists: existing `packages/_janet.nix` has multi args one per line? yes top args simple. Comments fine. `packages/nvim.nix` indentation likely okay. But lines like:
```
  entries = builtins.attrNames (builtins.readDir config);
  links =
    lib.concatStringsSep "\n" (
      map (
        name: ''
          ln -sfn ${lib.escapeShellArg "${config}/${name}"} "$config_root/${name}"
        ''
      ) (lib.filter (name: name != "nvim-pack-lock.json") entries)
    );
```
Alejandra probably formats `map` like this? Existing `modules/wm/theme.nix` line 36:
```
        map (p: dir + removePrefix c.magi.dir p) (
```
Let's inspect multi-line map example elsewhere.

**Tool: shell**

**Input:**
```json
{
  "command": "sed -n '25,50p' modules/wm/theme.nix; sed -n '25,42p' modules/dev/php.nix; sed -n '1,45p' modules/apps/term/foot.nix"
}
```

      };
      packages =
        mkOpt' (listOf package)
        (with pkgs; [
          # For GUIs
          fira
          ubuntu-classic

          # For editors/terminals
          dejavu_fonts
          fira-code
          fira-code-symbols
          symbola
          nerd-fonts.jetbrains-mono

          # For design software
          montserrat
          open-sans
        ]) "Complete font set. Setting it REPLACES the defaults. Must include `mono` and `sans`.";
      extraPackages =
        mkOpt' (listOf package) []
        "Fonts installed on top of `packages`. Use this to add to the defaults.";
    };

    cursor = {
      name = mkOpt' str "WhiteSur-cursors" "Cursor theme, by name";
      cfg.package.buildEnv {
        extensions = {
          enabled,
          all,
          ...
        }:
          enabled
          ++ map (
            name:
              all.${name}
                or (throw "modules.dev.php.extensions: unknown PHP extension '${name}'")
          )
          cfg.extensions;
      };
in {
  options.modules.dev.php = {
    enable = mkBoolOpt false;
    xdg.enable = mkBoolOpt devCfg.xdg.enable;
# modules/apps/term/foot.nix --- foot terminal
{
  self,
  lib,
  config,
  pkgs,
  ...
}:
with lib;
with self.lib; let
  cfg = config.modules.apps.term.foot;
  registry = builtins.fromJSON (builtins.readFile "${self.configDir}/theme/schemes.json");
  keys =
    concatMap
    (name:
      map (tone: "${name}-${tone}") (builtins.filter
        (tone: builtins.pathExists "${self.configDir}/theme/themes/${name}-${tone}.toml")
        ["dark" "light"]))
    (builtins.attrNames registry.schemes);
in {
  options.modules.apps.term.foot = with types; {
    enable = mkBoolOpt false;
  };

  config = mkIf cfg.enable {
    user.packages = with pkgs; [
      foot
      libsixel # image support in foot
    ];

    modules.shell.tmux.term = mkForce "foot";

    # Most remotes don't have foot's terminfo installed and I can't install it
    # on all of them.
    programs.ssh.extraConfig = ''
      Host *
        SetEnv TERM=xterm-256color
    '';

    # foot's colours are rendered from the active palette bundle by
    # theme.py into $XDG_CONFIG_HOME/foot/theme.ini. It is included last so it
    # takes precedence over both the stock and main configs. foot never reloads
    # its includes on its own and our main config is a read-only store symlink,
    # so theme.py pushes new palettes into live windows through
    # `magi @foot reload-colors` (config/foot/bin/reload-colors.zsh).


---

## Assistant

_Thinking:_

Alejandra style for `map (` multiline often:
```
map (
  name: ''
    ...
  ''
) (lib.filter ...)
```
Our current indentation matches likely. But maybe alejandra would put `)` after `map` differently. We can't know; if CI formatting check fails, minor. Maybe we can install alejandra from cargo? no network maybe; check cached? `ls ~/.cargo/bin`.

**Tool: shell**

**Input:**
```json
{
  "command": "ls ~/.cargo/bin | head -50; ls ~/.cache 2>/dev/null | head"
}
```

btm
cargo
cargo-clippy
cargo-fmt
cargo-miri
clippy-driver
rls
rust-analyzer
rustc
rustdoc
rustfmt
rust-gdb
rust-gdbgui
rust-lldb
rustup
stylua
air-ide
elixir_make
elixir-tools
erlang_ls
event-sound-cache.tdb.23289209f85d40fd80f8e15514480f17.x86_64-redhat-linux-gnu
evolution
flatpak
folks
fontconfig
ghcide


---

## Assistant

_Thinking:_

Could maybe use `nix` from `~/.nix-profile` absent. No.

One issue: in `lib/nixos.nix`, `packages = bySystem (system: withPkgs system {neovimNightly...} packages);` This passes `neovimNightly` extra arg to all packages. But `withPkgs` also filters packages based on `meta.platforms`. Okay. But in flake check tests, `flake.packages.${system}.nvim` computed with `neovimNightly` from input. Good.

Wait `self.inputs."neovim-nightly".packages.${system}.neovim`: Is `self.inputs` accessible inside `mkFlake`'s `perSystem`? yes as used in `nixpkgs ? self.inputs.nixpkgs`. But `self.inputs` maybe after `removeAttrs flake`? `self` refers original flake passed in; yes.

One possible improvement: package wrapper should preserve user's `QML_IMPORT_PATH` rather than overwrite; not critical. Could do:
```
export QML_IMPORT_PATH="${deps.qmlImportPath}''${QML_IMPORT_PATH:+:$QML_IMPORT_PATH}"
```
but `deps.qmlImportPath` string no spaces; let's prepend to be nice. Existing module sets exact because no existing path; standalone maybe user has own QML. But config expects qtdeclarative; prepending preserves. Use generated:
```
export QML_IMPORT_PATH=${lib.escapeShellArg deps.qmlImportPath}''${QML_IMPORT_PATH:+:$QML_IMPORT_PATH}
```
With `set -u`, `${QML_IMPORT_PATH:+...}` safe unset? In bash with nounset, `+` expansion on unset variable is safe? I think yes; check. Could skip to avoid syntax; exact matches module. Keep.

One possible issue: `writeShellApplication` with `runtimeInputs = deps.packages ++ [neovimNightly coreutils]`; does `runtimeInputs` support `python3.withPackages`? yes. But `neovimNightly` in runtimeInputs means `nvim` binary on PATH for plugin builds; good.

One subtle issue: relying on `vim.pack` installs into `$XDG_DATA_HOME/nvim-magi`; if user sets `XDG_DATA_HOME` relative or unset default; fine.

Now, maybe `config/nvim` symlink setup does not include `tests`? includes all; fine.

Should we add documentation comment to package about first-run plugin install? Already header. Maybe README? final explain.

Let's check `git diff --check` for whitespace.

**Tool: shell**

**Input:**
```json
{
  "command": "git diff --check; bash -n <<'EOF'\nexport NVIM_APPNAME='nvim-magi'\nconfig_root=\"${XDG_CONFIG_HOME:-$HOME/.config}/$NVIM_APPNAME\"\nmkdir -p \"$config_root\"\nln -sfn '/nix/store/x/config/nvim/init.lua' \"$config_root/init.lua\"\nlockfile=\"$config_root/nvim-pack-lock.json\"\nif [ ! -f \"$lockfile\" ]; then\n  cp '/nix/store/x/config/nvim/nvim-pack-lock.json' \"$lockfile\"\nfi\nchmod u+w \"$lockfile\"\nexport QML_IMPORT_PATH='/nix/store/q/lib/qt-6/qml'\nexec /nix/store/n/bin/nvim \"$@\"\nEOF\necho ok"
}
```

ok


---

## Assistant

_Thinking:_

We should maybe think whether package `nvim.nix` path and helper path names follow mapModules: `_nvim-deps.nix` skipped because prefix `_`; `nvim.nix` included; test path under `test/nixos/packages/nvim.nix` collected recursively; yes.

Wait `test/nixos/packages` directory has no default.nix; collectSuites recursively walks any dir not ending `.d`; yes picks `packages/nvim.nix` -> suite name `packages-nvim`. Good.

One thing: `_nvim-deps.nix` callPackage accepts `qt6` arg but `pkgs.callPackage` autoArgs includes `qt6`? Let's verify from old vim.nix used `pkgs.qt6.qtdeclarative`, so `qt6` attr exists. `pkgs.callPackage` autoArgs does include all top-level attrs? `callPackageWith pkgs` where `pkgs` is set; yes any attribute accessible as `pkgs.qt6` is in autoArgs. `luaPackages` too. Good.

Potential issue pynvim package arg: `python3.withPackages (ps: [ps.pynvim])`; `python3` package's `withPackages` attr exists and ps set includes pynvim. Good.

One concern: original module had `python3` and `python3Packages.pynvim` both in user packages maybe NixOS environment uses `python3Packages.pynvim` separately on PYTHONPATH? Actually NixOS' `python3Packages.pynvim` package when installed in profile might install under `lib/python3.x/site-packages`, and NixOS `environment.pathsToLink` maybe includes `lib/python...`? Home-manager `home.packages` likely creates profile with symlinks including `lib/python3.12/site-packages/pynvim` and python3 in profile may or may not see it via site-packages? Nix python is wrapped with NIX_PYTHONPREFIX? Actually Nix's python3 on PATH from profile uses site-packages only in its own store env, not profile; so original might not have worked; our python env is better. But could test `testRuntimeClosureCoversNyxDeps` maybe only names; fine.

Should we include `python3` package separately to preserve exact package count? If we add python env, it exposes `python3`, `pip` maybe; no need. But package test maybe says runtime closure cmd? no.

Potential issue when `deps` attrset used in module: `pkgs.callPackage ../../packages/_nvim-deps.nix {}` returns attrset whose `packages` includes derivations dependent on `pkgs`; okay.

One thing: In `packages/nvim.nix`, metadata `license = lib.licenses.mit;` maybe config/nvim is from Bekaboo/dot (GPL? dot repo maybe MIT? Not sure). No license file in repo; maybe avoid making license claim; other packages set license; could omit license to avoid incorrect. Not critical but maybe safer omit license? Nix packages don't require; `nix flake check` doesn't require. Existing packages all set license; but wrong license could be undesirable. Repo Magi itself? Check README/license maybe.

**Tool: shell**

**Input:**
```json
{
  "command": "ls | head -30; find . -maxdepth 2 -iname 'LICENSE*' -o -iname 'COPYING*' | head"
}
```

AGENTS.md
assets
bin
config
default.nix
docs
flake.lock
flake.nix
hosts
installer
install.zsh
lib
LICENSE
modules
overlays
packages
project.janet
README.md
session-9db19e3e-7a44-402d-a75b-66a755368cd8.md
shell.nix
templates
test
treefmt.nix
./LICENSE


---

## Assistant

_Thinking:_

Check license maybe MIT?

**Tool: shell**

**Input:**
```json
{
  "command": "head -5 LICENSE; git status --short"
}
```

The MIT License (MIT)

Copyright (c) 2016-2026 Henrik Lissner.

Permission is hereby granted, free of charge, to any person obtaining
## main...origin/main
 M lib/nixos.nix
 M modules/editors/vim.nix
?? packages/_nvim-deps.nix
?? packages/nvim.nix
?? test/nixos/packages/nvim.nix


---

## Assistant

_Thinking:_

MIT okay.

One thing: There is untracked session file? `session-...md` already exists maybe unrelated; don't touch.

Can we validate Nix syntax via simple bracket parser? Maybe use Python to inspect braces? Not reliable but our code clear. Could maybe use `rust` tree-sitter? no.

Let's think about `writeShellApplication` and `runtimeInputs` PATH: In generated script, `runtimeInputs` includes our wrapper deps. But `writeShellApplication` uses `writeTextFile` and might require `name` unique; okay. Package meta mainProgram works? writeShellApplication output derivation has name `nvim`; bin/nvim. Good.

Wait when using `(writeShellApplication {...}) // { passthru = ...; meta = ...; }`, does writeShellApplication commit `meta` into `.drv`? The derivation's `meta` is actually not part of drvPath necessarily; overriding meta via `//` changes attrset meta; `nix run` uses meta.mainProgram from attrset; works. Existing package psxtract uses `(writeShellScriptBin ...) // { meta = ...; }`; same pattern. Good.

Potential issue `writeShellApplication` function might not exist in older nixpkgs? nixos-unstable current yes; used widely? Search repo existing use writeShellApplication.

**Tool: shell**

**Input:**
```json
{
  "command": "grep -rn \"writeShellApplication\" . --exclude-dir=.git | head"
}
```

./packages/nvim.nix:11:  writeShellApplication,
./packages/nvim.nix:30:  (writeShellApplication {


---

## Assistant

_Thinking:_

It exists in nixpkgs.

Maybe verify no need to add package to flake `apps`; `nix run .#nvim` checks packages? Let's recall `nix run .#nvim` resolution: `nix run` looks up `apps.<system>.nvim` or `packages.<system>.nvim`. Yes I believe Nix looks in apps then packages? Actually `nix run .#foo` looks for `apps.<system>.foo`, then `packages.<system>.foo`? I think new Nix resolves `packages` too, yes commonly `nix run .#hello`. It uses `nix build --no-link .#foo` maybe installable resolution includes packages. Actually if you have `packages.x86_64-linux.foo` and `apps` absent, `nix run .#foo` works. Yes.

`nix shell .#nvim` installable resolves `packages`; yes.

Should we mention if `nix` unavailable in environment we couldn't run nix fmt/test? Yes final.

Wait, maybe user expects `nix run` from any directory without cloning: flake reference. Our package path includes `../config/nvim`; flake source includes all repo; okay.

One potential issue: package wrapper symlinks config from store; when running from a local checkout via `nix run .#nvim`, flake copies repo tree to store; symlink targets in `/nix/store/...-source/config/nvim`. Fine.

One potential issue: Nix flake source may not include `config/nvim` files if git ignored? It's tracked; fine. But `config/nvim/tests` etc tracked; `nvim-pack-lock.json` tracked (treefmt excludes but git tracked). fine.

Potential issue: package `passthru.deps` containing `packages` list with derivation cycles? helper not recursive; no.

Potential issue in test: `deps = pkg.passthru.deps.packages;` `pkg` is `(writeShellApplication ...) // { passthru = ...; }`; `pkg.passthru` exists. Good.

One thought: `builtins.attrNames (builtins.readDir config)` includes `nvim-pack-lock.json`; filter excludes. Good. If new file with no read permission? store okay.

Should we test symlink update behavior in simulation? Already basic. Fine.

Let's maybe run `stylua --check` not needed no Lua. Could run formatter on Nix impossible. Maybe use `npx` prettier no. We'll report.

Could final answer summarize changes and invocation, note verification limitation. Before final, maybe inspect `git diff --stat` doesn't show untracked; mention files. Done.

Wait possible Nix evaluation error from `withPkgs` on packages: `filterAttrs (_: v: !(v ? meta.platforms) || (elem system v.meta.platforms)) (...)`. It forces `v.meta.platforms`; our package is `(writeShellApplication ...) // { meta = ...}`; has meta.platforms; okay.
But `withPkgs` `pkgs.callPackage v (...)` uses `pkgs.callPackage v ...`; for `v = packages/nvim.nix` path? In `mapModules ./packages import`, `packages` attr values are functions? Wait `mapModules ./packages import`:
`mapModules = walk ...`; for regular .nix files, `fn path` = `import path`; so attr value is imported function. Then `withPkgs` calls `mapAttrs (_: v: pkgs.callPackage v (...)) packageAttrs`; works. Good.
In `flake.nix`, `packages = mapModules ./packages import;` then `mkFlake` package attr includes `nvim = fn path`. Extra arg `neovimNightly` passed to all package functions; function args include `...`, so extra ignored by others. Great.

One concern: `lib/nixos.nix` packages `withPkgs` is also used by `devShells`? devShells uses `withPkgs system {}`; no change. `checks` uses own call; no change.

Could maybe define `neovimNightly` in `mkFlake` reuse module? not needed.

Final answer concise with files and how to run, mention couldn't run nix due no nix in environment. Also mention first launch behavior vim.pack installs into `~/.local/share/nvim-magi`, lockfile at `~/.config/nvim-magi`, config symlinks. Good.

Implemented the standalone config wrapper around `config/nvim` for normal `vim.pack` first-run installs.

### Changes

- **`packages/nvim.nix`** — new `packages.<system>.nvim` package:
  - Wraps the `neovim-nightly` input with `bin/nvim` (`meta.mainProgram = "nvim"`).
  - Uses an isolated app dir, `NVIM_APPNAME=nvim-magi`:
    - config: `~/.config/nvim-magi`
    - plugin/data dir: `~/.local/share/nvim-magi`
  - Symlinks the packaged config tree into `stdpath('config')` while keeping `nvim-pack-lock.json` as a writable copy for `vim.pack`.
  - Exposes all runtime toolchains, LSPS, formatters, and `QML_IMPORT_PATH`.
  - Respects normal `vim.pack` first-run installation/build, including into the isolated data dir.

- **`packages/_nvim-deps.nix`** — shared dependency list used by both the standalone package and `modules/editors/vim.nix`, with Python wrapped together with `pynvim`.

- **`lib/nixos.nix`** — passes the nightly Neovim input to flake packages.

- **`modules/editors/vim.nix`** — now consumes the shared dependency list instead of duplicating it.

- **`test/nixos/packages/nvim.nix`** — evaluation tests for package metadata, isolated app config, QML path, and runtime toolchain coverage.

### Usage

```sh
nix run .#nvim
nix run .#nvim -- some-file
nix shell .#nvim
```

Then `nvim` from the shell uses the packaged config, with plugins installing via `vim.pack` on first launch into the isolated `nvim-magi` data directory.

I could not run `nix fmt`, `nix build`, or `magi test nixos` in this environment because Nix is not installed here; I did smoke-test the symlinked config layout against the local Neovim 0.13 with `NVIM_NO3RD=1` and confirmed it boots cleanly.
