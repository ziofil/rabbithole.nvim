# Galactic Pizza Co. playgrounds

One pizza company, seven codebases. Every folder is a small project with
types nested several levels deep, plus a quest at the top of the main file.
Open it, put the cursor on a type, and press `<leader>k` to follow it one
popup at a time, or `<leader>K` to see the whole rabbit hole as a map.

| Folder        | What it is                  | Start in              | Quest par |
|---------------|-----------------------------|-----------------------|-----------|
| `python/`     | dispatch terminal           | `main.py` (7 quests)  | 7         |
| `lua/`        | delivery drone scripts      | `drone.lua`           | 4         |
| `c/`          | oven control firmware       | `oven.c`              | 5         |
| `cpp/`        | kitchen robot controller    | `kitchen.cpp`         | 5         |
| `typescript/` | web ordering frontend       | `orders.ts`           | 4         |
| `rust/`       | courier routing engine      | `src/main.rs`         | 6         |
| `go/`         | billing service             | `main.go`             | 4         |

Each folder has the project file its language server looks for
(`pyproject.toml`, `.luarc.json`, `compile_flags.txt`, `tsconfig.json`,
`Cargo.toml`, `go.mod`), so the server sees it as its own project.
