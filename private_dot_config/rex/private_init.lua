local tools = {
  { name = "open_nvim", title = "Open Neovim", command = { "nvim" } },
  { name = "open_lazygit", title = "Open LazyGit", command = { "lazygit" }, floating = true },
  { name = "open_tuicr", title = "Open Tuicr", command = { "tuicr" }, floating = true },
  { name = "open_gh_dash", title = "Open gh-dash", command = { "gh-dash" }, floating = true },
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
      local layout = rex.layout.block {
        flavor = "com.superlogical.terminal.shell",
        options = {
          command = tool.command,
          cwd = terminal_cwd(ctx.block_id),
          interactive = true,
        },
      }

      local result, err
      if tool.floating then
        local window_id
        if ctx.block_id ~= nil then
          local origin, describe_err = rex.session.describe_block { block_id = ctx.block_id }
          if describe_err ~= nil then
            error(describe_err, 0)
          end
          window_id = origin.block.window_id
        end

        result, err = rex.session.new_layer {
          window_id = window_id,
          bounds = { 0.05, 0.05, 0.90, 0.90 },
          focus = true,
          layout = layout,
        }
      else
        result, err = rex.session.new_window {
          window_label = executable,
          layout = layout,
        }
      end
      if err ~= nil then
        error(err, 0)
      end
      return result
    end,
  }
end
