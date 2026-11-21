-- Switch Worktree…  Ctrl+Cmd+G   focus its session, or create one
-- Create Worktree…  Alt+Cmd+G    add a worktree and open its session

local lib = require("lib")

local function branch_name(ref)
  if ref == nil or ref == "" then return nil end
  return (ref:gsub("^refs/heads/", ""))
end

local function parse_worktrees(text)
  local trees = {}
  local current = nil
  local i = 1
  while i <= #text do
    local j = text:find("\0", i, true)
    if j == nil then break end
    local line = text:sub(i, j - 1)
    i = j + 1
    if line == "" then
      if current and current.path then trees[#trees + 1] = current end
      current = nil
    else
      current = current or {}
      local key, value = line:match("^(%S+)%s*(.*)$")
      if key == "worktree" then
        current.path = value
      elseif key == "HEAD" then
        current.head = value
      elseif key == "branch" then
        current.branch = branch_name(value)
      elseif key == "detached" then
        current.detached = true
      elseif key == "bare" then
        current.bare = true
      elseif key == "locked" then
        current.locked = true
      elseif key == "prunable" then
        current.prunable = true
      end
    end
  end
  if current and current.path then trees[#trees + 1] = current end
  return trees
end

local function list_worktrees(cwd)
  local listed = lib.git(cwd, "worktree", "list", "--porcelain", "-z")
  if not listed.ok then
    local message = (listed.stderr or ""):gsub("%s+$", "")
    if message == "" then message = "este directorio no está en un repositorio git" end
    lib.fail(message)
  end
  local trees = parse_worktrees(listed.stdout)
  if #trees == 0 then lib.fail("el repositorio no tiene worktrees") end

  local top = lib.git(cwd, "rev-parse", "--show-toplevel")
  local current = top.ok and top.stdout:gsub("%s+$", "") or nil
  return trees, current
end

local function label_for(tree)
  if tree.branch and tree.branch ~= "" then return tree.branch end
  return lib.basename(tree.path)
end

local function session_label(tree, trees)
  local name = label_for(tree)
  local repo = trees[1] and lib.basename(trees[1].path) or ""
  if repo ~= "" and repo ~= name then
    return lib.clamp(repo .. " · " .. name, 128)
  end
  return lib.clamp(name, 128)
end

local function pick_worktree(trees, current, requested)
  if requested ~= nil and requested ~= "" then
    for _, tree in ipairs(trees) do
      if tree.path == requested or lib.basename(tree.path) == requested or tree.branch == requested then
        return tree
      end
    end
    lib.fail("no hay un worktree llamado " .. requested)
  end

  local items = {}
  for _, tree in ipairs(trees) do
    local title = label_for(tree)
    local bits = {}
    if tree.path == current then bits[#bits + 1] = "aquí" end
    if tree.detached then bits[#bits + 1] = "detached" end
    if tree.bare then bits[#bits + 1] = "bare" end
    if tree.locked then bits[#bits + 1] = "locked" end
    if tree.prunable then bits[#bits + 1] = "prunable" end
    items[#items + 1] = {
      id = tree.path,
      title = title,
      subtitle = lib.shorten(tree.path),
      icon = "branch",
      detail = table.concat(bits, " · "),
      _current = tree.path == current,
    }
  end
  table.sort(items, function(a, b)
    if a._current ~= b._current then return a._current end
    return a.title < b.title
  end)
  for _, item in ipairs(items) do item._current = nil end

  local chosen, why = rex.ui.pick{
    title = "Worktree",
    placeholder = "Filtrar worktrees",
    confirm = "Ir",
    items = items,
  }
  if chosen == nil then
    if why == "cancelled" or why == nil then return nil end
    lib.fail("no se pudo mostrar el selector (" .. tostring(why) .. ")")
  end
  for _, tree in ipairs(trees) do
    if tree.path == chosen then return tree end
  end
  return nil
end

local function open_session(tree, trees)
  return lib.create_labeled_session(session_label(tree, trees), tree.path)
end

local function enter_worktree(ctx, tree, trees)
  if tree.prunable then lib.fail("ese worktree ya no se puede usar") end
  local exists = rex.exec({ "test", "-d", tree.path }, { timeout = 5 })
  if exists == nil or not exists.ok then
    lib.fail("ese worktree ya no existe: " .. tree.path)
  end

  local existing = lib.match_session(lib.session_index(), tree.path, session_label(tree, trees))
  local session_id, window_id, label, created
  if existing then
    session_id = existing.session_id
    label = existing.label
    created = false
  else
    session_id, window_id, label = open_session(tree, trees)
    created = true
  end
  return {
    session_id = session_id,
    window_id = window_id,
    label = label,
    path = tree.path,
    branch = tree.branch,
    created = created,
    shown = lib.show_session(ctx, session_id, window_id),
  }
end

local function absolute_path(path, cwd)
  path = lib.expand_user(path)
  if path:sub(1, 1) ~= "/" then path = cwd .. "/" .. path end
  local parent, name = path:match("^(.*)/([^/]+)$")
  if parent == nil or name == nil or name == "" or name == "." or name == ".." then
    lib.fail("directorio no válido")
  end
  local root = lib.canonical(parent)
  if root == nil then lib.fail("no existe " .. parent) end
  return root .. "/" .. name
end

local function valid_branch(name)
  if name == nil or name == "" then return false end
  if name:find("%s") or name:find("%c") then return false end
  if name:find("~") or name:find("%^") or name:find(":") then return false end
  if name:find("%?") or name:find("%*") or name:find("%[") or name:find("\\") then return false end
  if name:find("%.%.") or name:find("@{") or name:find("%.lock$") then return false end
  if name:find("^/") or name:find("//") or name:find("^%.") or name:find("/%.") then return false end
  if name:find("^%-") or name:find("/%-") or name:sub(-1) == "/" then return false end
  return name ~= "." and name ~= ".."
end

local function ask(title, fields)
  local value, why = rex.ui.input(fields)
  if value == nil then
    if why == "cancelled" or why == nil then return nil end
    lib.fail("no se pudo pedir " .. title .. " (" .. tostring(why) .. ")")
  end
  value = lib.trim(value)
  if value == "" then lib.fail(title .. " no puede estar vacío") end
  return value
end

local function default_worktree_path(trees, branch)
  local main = trees[1].path
  local parent = main:match("^(.*)/[^/]+$") or main
  local slug = branch:gsub("/", "-")
  return parent .. "/" .. lib.basename(main) .. "-" .. slug
end

local function outside_existing(path, trees)
  for _, tree in ipairs(trees) do
    local root = lib.canonical(tree.path) or tree.path
    if path == root or lib.is_inside(path, root) then
      lib.fail("ese directorio está dentro de un worktree existente")
    end
  end
end

local function add_worktree(cwd, branch, path, base)
  local heads = lib.git(cwd, "show-ref", "--verify", "--quiet", "refs/heads/" .. branch)
  local result
  if heads.ok then
    if base ~= nil and base ~= "" then
      lib.fail("la rama " .. branch .. " ya existe")
    end
    result = lib.git(cwd, "worktree", "add", path, branch)
  else
    if base ~= nil and base ~= "" then
      result = lib.git(cwd, "worktree", "add", "-b", branch, path, base)
    else
      result = lib.git(cwd, "worktree", "add", "-b", branch, path)
    end
  end
  if not result.ok then
    local message = (result.stderr or ""):gsub("%s+$", "")
    if message == "" then message = "no se pudo crear el worktree" end
    lib.fail(message)
  end
end

rex.action{
  name = "switch_worktree",
  title = "Switch Worktree…",
  description = "Elige un worktree del repositorio de este panel. Va a su sesión si ya existe y, si no, crea una.",
  category = "Git",
  keywords = "git worktree cambiar mover sesión session branch checkout worktrees",
  args = { path = "string?" },
  run = function(ctx, args)
    local cwd = lib.pane_dir(ctx)
    local trees, current = list_worktrees(cwd)
    local tree = pick_worktree(trees, current, args.path)
    if tree == nil then return end
    return enter_worktree(ctx, tree, trees)
  end,
}

rex.action{
  name = "create_worktree",
  title = "Create Worktree…",
  description = "Crea un worktree del repositorio de este panel y abre su sesión. Una rama nueva sale de HEAD.",
  category = "Git",
  keywords = "git worktree add crear rama branch new sesión session",
  args = { branch = "string?", path = "string?", base = "string?" },
  run = function(ctx, args)
    local cwd = lib.pane_dir(ctx)
    local trees = list_worktrees(cwd)

    local branch = args.branch
    if branch == nil or branch == "" then
      branch = ask("la rama", {
        title = "New worktree",
        placeholder = "feature/…",
        confirm = "Continue",
      })
      if branch == nil then return end
    else
      branch = lib.trim(branch)
    end
    if not valid_branch(branch) then lib.fail("nombre de rama no válido") end

    local path = args.path
    if path == nil or path == "" then
      path = ask("el directorio", {
        title = "Worktree directory",
        value = default_worktree_path(trees, branch),
        confirm = "Create",
      })
      if path == nil then return end
    else
      path = lib.trim(path)
    end
    path = absolute_path(path, cwd)
    outside_existing(path, trees)

    add_worktree(cwd, branch, path, args.base)
    trees = list_worktrees(cwd)
    for _, tree in ipairs(trees) do
      if tree.path == path or tree.branch == branch then
        local result = enter_worktree(ctx, tree, trees)
        result.created_worktree = true
        return result
      end
    end
    lib.fail("el worktree se creó, pero no aparece en la lista")
  end,
}

rex.bind("ctrl+cmd+g", "switch_worktree")
rex.bind("alt+cmd+g", "create_worktree")
