#!/usr/bin/env bash
# Builds the treesitter parsers the tests need into .parsers/parser/.
# Neovim ships C and Lua parsers itself; the rest are built from pinned
# grammar releases. Needs git and a C compiler.
#
#   scripts/build-parsers.sh
#   RABBITHOLE_PARSERS=.parsers nvim --headless --clean -u NONE -l tests/extent.lua
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
out="$root/.parsers/parser"
src="$root/.parsers/src"
mkdir -p "$out" "$src"

# name  repo                                  tag      subdir
grammars=(
  "python     tree-sitter/tree-sitter-python     v0.23.6  ."
  "typescript tree-sitter/tree-sitter-typescript v0.23.2  typescript"
  "tsx        tree-sitter/tree-sitter-typescript v0.23.2  tsx"
  "rust       tree-sitter/tree-sitter-rust       v0.23.2  ."
  "go         tree-sitter/tree-sitter-go         v0.23.4  ."
  "cpp        tree-sitter/tree-sitter-cpp        v0.23.4  ."
)

cc="${CC:-cc}"
for entry in "${grammars[@]}"; do
  read -r name repo tag subdir <<<"$entry"
  checkout="$src/${repo##*/}-$tag"
  if [ ! -d "$checkout" ]; then
    git -c advice.detachedHead=false clone --quiet --depth 1 --branch "$tag" "https://github.com/$repo.git" "$checkout"
  fi
  dir="$checkout/$subdir/src"
  files=("$dir/parser.c")
  [ -f "$dir/scanner.c" ] && files+=("$dir/scanner.c")
  "$cc" -O2 -shared -fPIC -I"$dir" "${files[@]}" -o "$out/$name.so"
  echo "built $name ($tag)"
done
