# 🐇 rabbithole.nvim

[![CI](https://github.com/ziofil/rabbithole.nvim/actions/workflows/ci.yml/badge.svg)](https://github.com/ziofil/rabbithole.nvim/actions/workflows/ci.yml)

**See everything a type is made of, all the way down.**

Put the cursor on a type and press `<leader>K`. Rabbithole asks your language
server what the type is built from, then what *those* are built from, and
shows it all as a tree:

```
╭ 🐇 Dispatch ──────────────────────────────────────────────╮
│▾ Dispatch                dispatch.py:17                   │
│├─ ▾ Galaxy               cosmos.py:38                     │
││  ├─ · dict              builtin                          │
││  ├─ · str               builtin                          │
││  └─ ▸ StarSystem        cosmos.py:33                     │
│├─ · list                 builtin                          │
│├─ ▾ Courier              couriers.py:19                   │
││  ├─ ◦ Protocol          typing.py:2091 (library)         │
││  ├─ · str               builtin                          │
││  ├─ ▸ Vehicle           couriers.py:13                   │
││  ├─ ▸ Pizza             menu.py:22                       │
││  ├─ ▸ Planet            cosmos.py:17                     │
││  └─ ▸ DeliveryReceipt   couriers.py:27                   │
│├─ ▾ OrderOrDisaster      dispatch.py:13                   │
││  ├─ ▸ Order             dispatch.py:11                   │
││  ├─ ▸ HalfEatenOrder    dispatch.py:12                   │
││  └─ ▸ Excuse            couriers.py:30                   │
│└─ ▾ Route                dispatch.py:10                   │
│   ├─ · list              builtin                          │
│   └─ ▸ Planet            cosmos.py:17                     │
╰ l expand · h collapse · E all · ⏎ peek · o open · q close ╯
```

Expand with `l`, collapse with `h`, expand a whole branch with `E`. Press
`<CR>` on any type to see its definition in a popup.

## Popups

`<leader>k` opens a type's definition in a popup. Press it again inside the
popup and a new one opens on top, slightly offset, so you can see the chain
you followed:

```
    queue: list[OrderOrDisaster]
    ╭ dispatch.py:13 ───────────────────────────────────────╮
    │type OrderOrDisaster = Order | HalfEatenOrder | Excuse │
    ╰───╭ dispatch.py:12 ───────────────────────────────────────────────────────────╮
        │type HalfEatenOrder = tuple[Planet, list[Slice]]  # the courier got hungry │
        ╰───╭ menu.py:32 ────────────────────────────╮──────────────────────────────╯
            │type Slice = tuple[Pizza, Fraction]     │
            ╰───╭ menu.py:22 ──────────────────────────────────────────────╮
                │@dataclass                                                │
                │class Pizza:                                              │
                │    name: str                                             │
                │    crust: Crust                                          │
                │    sauce: Sauce                                          │
                │    cheese: CheeseBlend                                   │
                │    toppings: list[Topping] = field(default_factory=list) │
                │    secret: SecretIngredient | None = None                │
                ╰──────────────────────────────────────────────────────────╯
```

Each popup shows the real file, so the language server, treesitter and your
mappings all work inside it.

## Features

- **The whole structure at once.** The map resolves every type a definition
  uses, level by level, down to builtins like `int` or `uint16_t`.
- **Stays readable.** Each type is expanded once, where it first appears.
  Repeats say "see above", standard-library types are leaves, and cycles are
  marked `↺`.
- **Works with any language server.** Tested with Python, Lua, C, C++,
  TypeScript, Rust and Go. Most languages need no special support.
- **Popups fit the definition**: a whole class, struct or alias, with its doc
  comments, decorators and attributes, not a fixed-size window.
- **Understands types in comments**, such as LuaCATS `---@class`,
  `---@field` and `---@alias`.
- **`q` closes the top popup, `Q` closes all.** Outside a popup both keys keep
  their usual meaning.

## Requirements

- Neovim 0.11 or newer
- A language server attached to the buffer
- Recommended: the treesitter parser for the language (`:TSInstall <lang>`).
  The map needs it to find type names, except in Lua.

## Installation

[lazy.nvim](https://github.com/folke/lazy.nvim):

```lua
{
  "ziofil/rabbithole.nvim",
  event = "LspAttach",
  opts = {},
}
```

Neovim's built-in package manager (0.12+):

```lua
vim.pack.add({ "https://github.com/ziofil/rabbithole.nvim" })
require("rabbithole").setup()
```

Then run `:checkhealth rabbithole` from a source file to check that its
language server and parser are found.

## Usage

| Key         | Where          | Action                                            |
|-------------|----------------|---------------------------------------------------|
| `<leader>K` | anywhere       | open the type map for the type under the cursor   |
| `<leader>k` | anywhere       | open a popup with the definition under the cursor |
| `l` / `h`   | in the map     | expand / collapse (or go to the parent)           |
| `E`         | in the map     | expand everything below the cursor                |
| `<CR>`      | in the map     | open the definition in a popup                    |
| `o`         | in the map     | open the definition in the window you came from   |
| `q`         | map or popup   | close the map, or the top popup                   |
| `Q`         | inside a popup | close all popups                                  |

In the map: `▸` can be expanded, `◦` is outside your project, `·` is a
builtin, `↺` is a cycle.

Commands: `:RabbitholeMap`, `:Rabbithole`, `:RabbitholeClose`,
`:RabbitholeClose!` (closes all popups).

## Configuration

These are the defaults:

```lua
require("rabbithole").setup({
  keymap = "<leader>k",               -- popup; false to create no mapping
  map_keymap = "<leader>K",           -- type map; false to create no mapping
  method = "textDocument/definition", -- or "textDocument/typeDefinition"
  close_key = "q",
  close_all_key = "Q",
  offset = { row = 2, col = 4 },      -- shift between stacked popups
  min_width = 40,
  max_width = 100,
  max_height = 20,
  border = nil,                       -- nil: 'winborder' if set, else "rounded"
  close_on_leave = true,              -- close popups and map when you go to a normal window
  map = {
    initial_depth = 2,                -- levels resolved when the map opens
    max_depth = 8,                    -- how deep E goes
    max_nodes = 400,                  -- E stops after this many types
    max_height = 30,
  },
})
```

The full reference is in `:help rabbithole`.

## How it works

Finding a definition is a standard language-server request, so it works the
same in every language. Two things are language-specific:

- **Which lines make up a definition.** Treesitter climbs from the name to the
  outermost node inside a container (the file, a block, a `*_list` node, an
  `#ifdef`) and adds the comments and attributes right above it. Without a
  parser, the server's range or indentation is used.
- **Which names in a definition are types.** Most grammars mark them as
  `type_identifier` (C, C++, TypeScript, Rust, Go, Java, and others), so no
  per-language code is needed. Python (annotations, base classes, aliases) and
  Lua (LuaCATS comments) have their own rules.

## Playground

[`playground/`](playground/) has one intergalactic pizza company written in
seven languages, each with deeply nested types and a quest. Start with
`playground/python/main.py`.

## Development

```sh
scripts/build-parsers.sh   # treesitter parsers for the tests, into .parsers/
export RABBITHOLE_PARSERS=.parsers

nvim --headless --clean -u NONE -l tests/extent.lua   # which lines make up a definition
nvim --headless --clean -u NONE -l tests/refs.lua     # which names the map finds
nvim --headless --clean -u NONE -l tests/map.lua      # the map, with real language servers
nvim --headless --clean -u NONE -l tests/e2e.lua      # popup chains, with real language servers
nvim --headless --clean -u NONE -l tests/smoke.lua    # popup stacking and closing (needs pyright)
```

Tests that need a language server skip languages whose server isn't
installed. CI installs all of them and runs everything on Neovim 0.11, stable
and nightly. Lua is formatted with
[StyLua](https://github.com/JohnnyMorganz/StyLua): `stylua lua plugin tests`.

## License

MIT
