-- Talking to the language server: "where is the definition of the thing at
-- this position?", for popups and for the type map.

local M = {}

M.timeout_ms = 10000

--- Load a buffer in the background and detect its filetype, so treesitter
--- and language servers attach. If the file is open in another Nvim (a swap
--- file exists), open it anyway instead of failing with E325.
---@return boolean ok, string? err
function M.prepare_buffer(buf)
  if not vim.api.nvim_buf_is_loaded(buf) then
    local saved = vim.o.shortmess
    vim.opt.shortmess:append("A") -- don't stop at the swap file warning
    local ok, err = pcall(vim.fn.bufload, buf)
    vim.o.shortmess = saved
    if not ok then
      return false, err
    end
  end
  -- bufload doesn't trigger FileType, so nothing would attach to a file
  -- that was never opened before.
  if vim.bo[buf].filetype == "" then
    vim.api.nvim_buf_call(buf, function()
      vim.cmd("filetype detect")
    end)
  end
  return true
end

---@return vim.lsp.Client?
function M.client(buf, method)
  return vim.lsp.get_clients({ bufnr = buf, method = method })[1]
end

--- Servers sometimes return several definitions (lua_ls returns both an
--- alias and the builtin type behind it). Prefer the one in the same file,
--- then one inside the project, then whatever came first.
local function pick(locs, buf, root)
  local here = vim.uri_from_bufnr(buf)
  local function score(loc)
    local uri = loc.targetUri or loc.uri
    if uri == here then
      return 0
    end
    if root and vim.startswith(vim.uri_to_fname(uri), root .. "/") then
      return 1
    end
    return 2
  end
  local best = locs[1]
  for _, loc in ipairs(locs) do
    if score(loc) < score(best) then
      best = loc
    end
  end
  return best
end

---@class rabbithole.Location
---@field fname string
---@field buf integer       buffer number (may not be loaded yet, see M.load)
---@field line integer      0-based
---@field character integer column in the client's position encoding
---@field col integer?      0-based byte column, set by M.load
---@field target_range table? LocationLink.targetRange, if the server sent one
---@field others integer    how many other definitions the server returned
---@field encoding string

--- Ask `client` for the definition at (line, col) of `buf` (0-based, byte
--- column). Calls `cb(loc)` or `cb(nil, err)` exactly once.
---@param cb fun(loc: rabbithole.Location?, err: string?)
function M.definition(client, method, buf, line, col, cb)
  local done = false
  local function finish(loc, err)
    if not done then
      done = true
      cb(loc, err)
    end
  end

  if not vim.lsp.buf_is_attached(buf, client.id) then
    vim.lsp.buf_attach_client(buf, client.id)
  end
  local text = vim.api.nvim_buf_get_lines(buf, line, line + 1, false)[1] or ""
  local params = {
    textDocument = { uri = vim.uri_from_bufnr(buf) },
    position = { line = line, character = vim.str_utfindex(text, client.offset_encoding, col, false) },
  }

  local sent = client:request(method, params, function(err, result)
    if err then
      return finish(nil, err.message)
    end
    if not result or vim.tbl_isempty(result) then
      return finish(nil)
    end
    local locs = vim.islist(result) and result or { result }
    local loc = pick(locs, buf, client.root_dir)
    local uri = loc.targetUri or loc.uri
    local range = loc.targetSelectionRange or loc.range
    finish({
      fname = vim.uri_to_fname(uri),
      buf = vim.uri_to_bufnr(uri),
      line = range.start.line,
      character = range.start.character,
      target_range = loc.targetRange,
      others = #locs - 1,
      encoding = client.offset_encoding,
    })
  end, buf)

  if not sent then
    finish(nil, "the language server did not accept the request")
  else
    vim.defer_fn(function()
      finish(nil, "the language server did not answer in time")
    end, M.timeout_ms)
  end
end

--- Load the location's buffer and work out its byte column.
---@param loc rabbithole.Location
---@return boolean ok, string? err
function M.load(loc)
  local ok, err = M.prepare_buffer(loc.buf)
  if not ok then
    return false, ("could not open %s: %s"):format(loc.fname, tostring(err))
  end
  if not loc.col then
    local text = vim.api.nvim_buf_get_lines(loc.buf, loc.line, loc.line + 1, false)[1] or ""
    loc.col = vim.str_byteindex(text, loc.encoding, loc.character, false)
  end
  return true
end

return M
