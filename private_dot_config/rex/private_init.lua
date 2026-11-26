local tools = {
  { name = "open_nvim", title = "Open Neovim", command = { "nvim" }, split = true },
  { name = "open_lazygit", title = "Open LazyGit", command = { "lazygit" } },
  { name = "open_tuicr", title = "Review Commits in Tuicr", command = { "tuicr" } },
  {
    name = "review_working_tree_in_tuicr",
    title = "Review Working Tree in Tuicr",
    command = { "tuicr", "--working-tree" },
  },
  {
    name = "review_pr_in_tuicr",
    title = "Review PR or MR in Tuicr…",
    command = {
      "sh",
      "-c",
      [=[
printf 'PR or MR number or URL: '
IFS= read -r target || exit 0
case "$target" in
  *[![:space:]]*) exec tuicr tui pr -- "$target" ;;
esac
]=],
    },
    keywords = "tuicr",
  },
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

local function launch_tool(block_id, command, split)
  local layout = rex.layout.block {
    flavor = "com.superlogical.terminal.shell",
    options = {
      command = command,
      cwd = terminal_cwd(block_id),
      interactive = true,
    },
  }

  local result, err
  if split then
    result, err = rex.session.new_split {
      anchor_id = block_id,
      direction = "horizontal",
      side = "after",
      focus = true,
      layout = layout,
    }
  else
    local window_id
    if block_id ~= nil then
      local origin, describe_err = rex.session.describe_block { block_id = block_id }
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
  end
  if err ~= nil then
    error(err, 0)
  end
  return result
end

for _, tool in ipairs(tools) do
  local executable = tool.command[1]
  rex.action {
    name = tool.name,
    title = tool.title,
    category = "Tools",
    keywords = tool.keywords or executable:gsub("-", ""),
    run = function(ctx)
      return launch_tool(ctx.block_id, tool.command, tool.split)
    end,
  }
end
