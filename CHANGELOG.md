# Changelog

## Unreleased

- Popups open right under the line they were opened from (or just above it,
  when there is more room there), so that line stays visible. This replaces
  the fixed `offset` option, which has been removed.

## v0.1.0 (2026-12-01)

First release.

- **Type map** (`<leader>K`): a tree of everything the type under the cursor
  is made of, resolved through the language server down to builtins. Each
  type is expanded where it first appears; repeats say "see above", library
  types are leaves, cycles are marked.
- **Popups** (`<leader>k`): the definition under the cursor in a popup.
  Popups stack, each slightly offset from the one below. `q` closes the top
  popup, `Q` closes all; outside popups both keys keep their usual meaning.
- Works with any language server. Popups are sized with treesitter when the
  parser is installed, otherwise with the server's range or indentation.
- Tested with Python, Lua (including LuaCATS annotations), C, C++,
  TypeScript, Rust and Go.
- When the server returns several definitions, prefers the one in the same
  file or project.
- `:checkhealth rabbithole`, `:help rabbithole`.
