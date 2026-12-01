-- :checkhealth rabbithole
local M = {}

function M.check()
  local health = vim.health
  local config = require("rabbithole").config

  health.start("Neovim")
  if vim.fn.has("nvim-0.11") == 1 then
    health.ok("Neovim " .. tostring(vim.version()))
  else
    health.error("Neovim 0.11 or newer is required, found " .. tostring(vim.version()))
  end

  health.start("Key mappings")
  for _, m in ipairs({
    { option = "keymap", desc = "Rabbithole: peek definition", what = "opens a popup", command = ":Rabbithole" },
    { option = "map_keymap", desc = "Rabbithole: type map", what = "opens the type map", command = ":RabbitholeMap" },
  }) do
    local key = config[m.option]
    if key then
      local map = vim.fn.maparg(key, "n", false, true)
      if map.desc == m.desc then
        health.ok(("%s %s"):format(key, m.what))
      elseif vim.tbl_isempty(map) then
        health.info(("%s is not mapped yet (call require('rabbithole').setup())"):format(key))
      else
        health.warn(("%s is mapped to something else"):format(key), {
          ("Pick another key with setup({ %s = ... })"):format(m.option),
        })
      end
    else
      health.info(("No mapping (%s = false). Use %s"):format(m.option, m.command))
    end
  end

  -- The rest is about the buffer you ran :checkhealth from.
  -- :checkhealth opens its own tab; look at the window in the previous one.
  local buf = -1
  local prev = vim.fn.tabpagenr("#")
  if prev > 0 then
    local tab = vim.api.nvim_list_tabpages()[prev]
    buf = vim.api.nvim_win_get_buf(vim.api.nvim_tabpage_get_win(tab))
  end
  if buf < 1 or not vim.api.nvim_buf_is_valid(buf) or vim.bo[buf].buftype ~= "" then
    health.start("Current buffer")
    health.info("Run :checkhealth rabbithole from a source file to check its language server and parser")
    return
  end
  local ft = vim.bo[buf].filetype
  health.start(("Current buffer (%s)"):format(ft ~= "" and ft or "no filetype"))

  local clients = vim.lsp.get_clients({ bufnr = buf, method = config.method })
  if #clients > 0 then
    health.ok(("Language server: %s"):format(clients[1].name))
  else
    health.warn(("No attached language server supports %s"):format(config.method), {
      "Rabbithole needs a language server for this filetype",
    })
  end

  local lang = vim.treesitter.language.get_lang(ft) or ft
  local ok, added = pcall(vim.treesitter.language.add, lang)
  if ok and added then
    health.ok(("Treesitter parser: %s"):format(lang))
  else
    health.warn(("No treesitter parser for %s"):format(lang), {
      "Popups will be sized from the language server's range or from indentation",
      "Install the parser for more accurate popups, e.g. :TSInstall " .. lang,
    })
  end
end

return M
