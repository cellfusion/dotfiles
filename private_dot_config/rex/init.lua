local tools = {
  { name = "open_nvim", title = "Open Neovim", command = { "nvim" } },
  { name = "open_lazygit", title = "Open LazyGit", command = { "lazygit" } },
  { name = "open_tuicr", title = "Open Tuicr", command = { "tuicr" } },
  { name = "open_gh_dash", title = "Open gh-dash", command = { "gh-dash" } },
}

local function terminal_cwd(block_id)
  if not block_id then
    return nil
  end

  local process = rex.block.call("com.superlogical.terminal", "process", { block_id = block_id })
  if not process then
    return nil
  end

  return (process.foreground and process.foreground.cwd) or (process.child and process.child.cwd)
end

for _, tool in ipairs(tools) do
  local executable = tool.command[1]
  rex.action {
    name = tool.name,
    title = tool.title,
    category = "Tools",
    keywords = executable:gsub("-", ""),
    run = function(ctx)
      local window, err = rex.session.new_window {
        window_label = executable,
        layout = rex.layout.block {
          flavor = "com.superlogical.terminal.shell",
          options = {
            command = tool.command,
            cwd = terminal_cwd(ctx.block_id),
            interactive = true,
          },
        },
      }
      if err ~= nil then
        error(err, 0)
      end
      return window
    end,
  }
end
