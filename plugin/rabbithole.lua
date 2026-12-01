if vim.g.loaded_rabbithole then
  return
end
vim.g.loaded_rabbithole = true

vim.api.nvim_create_user_command("Rabbithole", function()
  require("rabbithole").peek()
end, { desc = "Peek at the definition under the cursor" })

vim.api.nvim_create_user_command("RabbitholeMap", function()
  require("rabbithole").map()
end, { desc = "Show everything the type under the cursor is made of" })

vim.api.nvim_create_user_command("RabbitholeClose", function(args)
  local rabbithole = require("rabbithole")
  if args.bang then
    rabbithole.close_all()
  else
    rabbithole.close()
  end
end, { bang = true, desc = "Close the top Rabbithole popup (! closes all)" })
