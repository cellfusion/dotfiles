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
  {
    name = "request_file_edit_in_tuicr",
    title = "Request File Edit in Tuicr…",
    requires_cwd = true,
    command = {
      "sh",
      "-c",
      [=[
fail() { printf 'Request File Edit in Tuicr: %s\n' "$1" >&2; exit 1; }
newline='
'

cd -P -- "$1" || fail 'Cannot enter the originating terminal directory.'
top=$(git rev-parse --show-toplevel && printf '.') || fail 'The originating terminal is not in a Git worktree.'
cd -P -- "${top%"$newline."}" || fail 'Cannot enter the Git worktree root.'
root=$PWD
prefix=${root%/}/
command -v omp >/dev/null 2>&1 || fail 'OMP is not on PATH.'

picked=$(tv files --no-remote && printf '.') || fail 'The file picker failed.'
picked=${picked%.}
picked=${picked%"$newline"}
[ -n "$picked" ] || exit 0
case "$picked" in
  *"$newline"*) fail 'Select exactly one file without a newline in its path.' ;;
  /*) ;;
  *) picked=$prefix$picked ;;
esac

file=$(realpath "$picked" && printf '.') || fail 'Cannot resolve the selected path.'
file=${file%"$newline."}
case "$file" in
  *"$newline"*) fail 'The resolved file path contains a newline.' ;;
  "$prefix"*) ;;
  *) fail 'The selected file resolves outside the Git worktree.' ;;
esac
[ -f "$file" ] || fail 'The selected path is not a regular file.'
relative=${file#"$prefix"}

tmp=$(realpath /tmp) || fail 'Cannot resolve the temporary directory.'
case "$tmp/" in
  "$prefix"*) fail 'Cannot create a review outside this worktree.' ;;
esac
review=$(mktemp -d "$tmp/rex-tuicr.XXXXXXXX") || fail 'Cannot create a private review directory.'
trap 'rm -rf -- "$review"' EXIT
trap 'exit 1' HUP INT TERM
mkdir -- "$review/file" "$review/home" "$review/data" || fail 'Cannot initialize the private review.'
snapshot=$review/file/${file##*/}
cp -- "$file" "$snapshot" || fail 'Cannot copy the selected file for review.'
checksum=$(shasum -a 256 <"$snapshot") || fail 'Cannot checksum the review snapshot.'
cmp -s "$file" "$snapshot" || fail 'The selected file changed while preparing the review.'

config_home=${XDG_CONFIG_HOME:-$HOME/.config}
exported=$(
  cd -P -- "$review" &&
    HOME="$review/home" XDG_DATA_HOME="$review/data" XDG_CONFIG_HOME="$config_home" \
      tuicr --file "$snapshot" --stdout --no-update-check
) || fail 'Tuicr did not complete the review.'
case "$exported" in
  *[![:space:]]*) ;;
  *) exit 0 ;;
esac

[ -f "$snapshot" ] && [ ! -L "$snapshot" ] &&
  current=$(shasum -a 256 <"$snapshot") && [ "$current" = "$checksum" ] ||
  fail 'The review snapshot changed; annotate the file again.'
[ -f "$file" ] && resolved=$(realpath "$picked" && printf '.') &&
  [ "${resolved%"$newline."}" = "$file" ] && cmp -s "$file" "$snapshot" ||
  fail 'The selected file changed; annotate it again.'

request=$review/request.md
printf '%s\n' "$exported" >"$request" || fail 'Cannot write the review export.'
prompt=$(printf 'Apply the attached Tuicr review. Edit only this worktree-relative file:\n%s\nAll file labels in the export refer to that file, not the temporary review copy. Do not edit any other files.' "$relative")
if omp --no-session --allow-home "@$request" "$prompt"; then
  exit 0
fi
trap - EXIT
fail "OMP exited unsuccessfully. Review export kept at $request"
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

local function launch_tool(block_id, tool)
  local cwd = terminal_cwd(block_id)
  local command = tool.command
  if tool.requires_cwd then
    if not cwd or cwd:sub(1, 1) ~= "/" then
      error("Request File Edit in Tuicr needs an originating terminal directory.", 0)
    end
    command = { command[1], command[2], command[3], tool.name, cwd }
  end
  local layout = rex.layout.block {
    flavor = "com.superlogical.terminal.shell",
    options = {
      command = command,
      cwd = cwd,
      interactive = true,
    },
  }

  local result, err
  if tool.split then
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
      return launch_tool(ctx.block_id, tool)
    end,
  }
end
