-- Shared setup for the end-to-end tests (tests/e2e.lua, tests/map.lua).
--
-- Without REAL_CONFIG, configures whichever language servers are installed
-- and loads rabbithole from this checkout. With REAL_CONFIG=1 (run through
-- `nvim --headless -c "luafile ..."`), uses your own config instead.
--
--   RABBITHOLE_PARSERS=dir1:dir2   extra treesitter parser dirs (parser/<lang>.so)
--   RABBITHOLE_REQUIRE_ALL=1       a language without a server is a failure (CI)

local H = {}

H.real = os.getenv("REAL_CONFIG") ~= nil
H.root = vim.fn.getcwd()
H.require_all = os.getenv("RABBITHOLE_REQUIRE_ALL") ~= nil

function H.log(...)
  io.stdout:write(table.concat(vim.tbl_map(tostring, { ... }), " ") .. "\n")
end

H.servers = {
  python = {
    name = "pyright",
    cmd = { "pyright-langserver", "~/.local/share/nvim/mason/bin/pyright-langserver" },
    args = { "--stdio" },
    markers = { "pyproject.toml" },
  },
  lua = {
    name = "lua_ls",
    cmd = { "lua-language-server", "~/.local/share/nvim/mason/bin/lua-language-server" },
    args = {},
    markers = { ".luarc.json" },
  },
  c = {
    name = "clangd",
    cmd = { "clangd", "/opt/homebrew/opt/llvm/bin/clangd" },
    args = {},
    markers = { "compile_flags.txt" },
  },
  cpp = {
    name = "clangd",
    cmd = { "clangd", "/opt/homebrew/opt/llvm/bin/clangd" },
    args = {},
    markers = { "compile_flags.txt" },
  },
  typescript = {
    name = "ts_ls",
    cmd = { "typescript-language-server" },
    args = { "--stdio" },
    markers = { "tsconfig.json" },
  },
  rust = { name = "rust_analyzer", cmd = { "rust-analyzer" }, args = {}, markers = { "Cargo.toml" } },
  go = { name = "gopls", cmd = { "gopls" }, args = {}, markers = { "go.mod" } },
}

local function exe(candidates)
  for _, candidate in ipairs(candidates) do
    local path = vim.fn.exepath(vim.fn.expand(candidate))
    if path ~= "" then
      return path
    end
  end
end

function H.setup()
  vim.notify = function(msg)
    H.log("    notify: " .. msg)
  end
  if H.real then
    return
  end
  vim.opt.rtp:prepend(H.root)
  vim.opt.rtp:append(vim.fn.stdpath("data") .. "/site")
  for dir in (os.getenv("RABBITHOLE_PARSERS") or ""):gmatch("[^:]+") do
    vim.opt.rtp:append(dir)
  end
  local configs = {}
  for lang, server in pairs(H.servers) do
    local cmd = exe(server.cmd)
    server.available = cmd ~= nil
    if cmd then
      local cfg = configs[server.name]
        or {
          cmd = vim.list_extend({ cmd }, server.args),
          filetypes = {},
          root_markers = server.markers,
          -- nvim-lspconfig's pyright defaults; pyright stalls with a project root without them.
          settings = {
            python = {
              analysis = { autoSearchPaths = true, useLibraryCodeForTypes = true, diagnosticMode = "openFilesOnly" },
            },
          },
        }
      table.insert(cfg.filetypes, lang)
      configs[server.name] = cfg
    end
  end
  for name, cfg in pairs(configs) do
    vim.lsp.config(name, cfg)
    vim.lsp.enable(name)
  end
  vim.cmd("filetype on")
  require("rabbithole").setup()
end

--- Open a fixture project file and wait for its language server. Some servers
--- (rust-analyzer) answer with nothing while indexing, so the definition at
--- `warm_pattern` is requested until it resolves.
---@return integer? buf  nil when the language has no server
function H.open(lang, file, warm_pattern)
  pcall(function()
    require("rabbithole").close_all()
    require("rabbithole.map").close()
  end)
  vim.cmd("silent! only")
  vim.cmd("edit! " .. H.root .. "/" .. file)
  local buf = vim.api.nvim_get_current_buf()
  if not H.real and not H.servers[lang].available then
    return nil
  end
  local ready = vim.wait(20000, function()
    local c = vim.lsp.get_clients({ bufnr = buf, method = "textDocument/definition" })[1]
    return c ~= nil and c.initialized
  end, 50)
  if not ready then
    return nil
  end
  local client = vim.lsp.get_clients({ bufnr = buf, method = "textDocument/definition" })[1]
  vim.fn.search(warm_pattern, "w")
  local deadline = vim.uv.now() + 90000
  while vim.uv.now() < deadline do
    local params = vim.lsp.util.make_position_params(0, client.offset_encoding)
    local res = client:request_sync("textDocument/definition", params, 10000, buf)
    if res and res.result and not vim.tbl_isempty(res.result) then
      break
    end
    vim.wait(1000)
  end
  vim.fn.cursor(1, 1)
  return buf
end

--- Print the results and exit with the right status.
function H.finish(results, failures)
  H.log("\n" .. table.concat(results, "\n"))
  vim.cmd(failures == 0 and "qa!" or "cq!")
end

return H
