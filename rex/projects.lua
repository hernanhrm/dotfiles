-- Open Project…  Ctrl+Cmd+O
-- Search main repositories under ~/Documents/work, then focus or create a session.
-- A top-level folder that is not a repo is an organization. Linked worktrees are skipped.

local lib = require("lib")

local PROJECTS = (os.getenv("HOME") or "") .. "/Documents/work"

local LIST_PROJECTS = [[
root=$1
is_main_repo() {
  dir=$1
  [ -e "$dir/.git" ] || return 1
  gitdir=$(git -C "$dir" rev-parse --path-format=absolute --git-dir 2>/dev/null) || return 1
  common=$(git -C "$dir" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || return 1
  [ "$gitdir" = "$common" ]
}
for dir in "$root"/*/; do
  [ -d "$dir" ] || continue
  dir=${dir%/}
  name=${dir##*/}
  case $name in .*) continue ;; esac
  if is_main_repo "$dir"; then
    printf '%s\t\n' "$dir"
  elif [ ! -e "$dir/.git" ]; then
    for child in "$dir"/*/; do
      [ -d "$child" ] || continue
      child=${child%/}
      cname=${child##*/}
      case $cname in .*) continue ;; esac
      if is_main_repo "$child"; then
        printf '%s\t%s\n' "$child" "$name"
      fi
    done
  fi
done
]]

local function list_projects()
  local root = lib.canonical(PROJECTS)
  if root == nil then lib.fail("no existe " .. lib.shorten(PROJECTS)) end
  local listed, err = rex.exec({
    "/bin/sh", "-c", LIST_PROJECTS, "sh", root,
  }, { timeout = 5 })
  if listed == nil then lib.fail(err or "no se pudieron listar los proyectos") end
  if not listed.ok then
    local message = (listed.stderr or ""):gsub("%s+$", "")
    if message == "" then message = "no se pudieron listar los proyectos" end
    lib.fail(message)
  end
  local projects = {}
  for line in listed.stdout:gmatch("[^\n]+") do
    local path, org = line:match("^([^\t]+)\t(.*)$")
    if path then
      projects[#projects + 1] = {
        path = lib.canonical(path) or path,
        org = org ~= "" and org or nil,
      }
    end
  end
  table.sort(projects, function(a, b)
    local an, bn = lib.basename(a.path), lib.basename(b.path)
    if an ~= bn then return an < bn end
    return (a.org or "") < (b.org or "")
  end)
  if #projects == 0 then lib.fail("no hay proyectos en " .. lib.shorten(root)) end
  return projects
end

local function project_label(path)
  return lib.clamp(lib.basename(path), 128)
end

local function find_project(projects, requested)
  if requested == nil or requested == "" then return nil end
  requested = lib.trim(requested)
  if requested == "" then return nil end
  local wanted = lib.expand_user(requested)
  if wanted:sub(1, 1) == "/" then
    wanted = lib.canonical(wanted) or wanted
  end
  local matches = {}
  for _, project in ipairs(projects) do
    local name = lib.basename(project.path)
    local qualified = project.org and (project.org .. "/" .. name) or nil
    if project.path == wanted
      or name == requested
      or lib.shorten(project.path) == requested
      or qualified == requested
      or (project.org and project.org .. " · " .. name == requested) then
      matches[#matches + 1] = project
    end
  end
  if #matches == 1 then return matches[1].path end
  if #matches == 0 then lib.fail("no hay un proyecto llamado " .. requested) end
  lib.fail("hay varios proyectos llamados " .. requested)
end

local function pick_project(projects, requested)
  local direct = find_project(projects, requested)
  if direct then return direct end

  local index = lib.session_index()
  local items = {}
  for _, project in ipairs(projects) do
    local item = {
      id = project.path,
      title = lib.basename(project.path),
      subtitle = project.org or lib.shorten(project.path),
      icon = "folder",
    }
    if lib.match_session(index, project.path, project_label(project.path)) then
      item.detail = "abierta"
    end
    items[#items + 1] = item
  end

  local chosen, why = rex.ui.pick{
    title = "Project",
    placeholder = "Buscar proyectos",
    confirm = "Abrir",
    items = items,
  }
  if chosen == nil then
    if why == "cancelled" or why == nil then return nil end
    lib.fail("no se pudo mostrar el selector (" .. tostring(why) .. ")")
  end
  return chosen
end

local function enter_project(ctx, path)
  local exists = rex.exec({ "test", "-d", path }, { timeout = 5 })
  if exists == nil or not exists.ok then
    lib.fail("ese proyecto ya no existe: " .. path)
  end

  local label = project_label(path)
  local existing = lib.match_session(lib.session_index(), path, label)
  local session_id, window_id, created
  if existing then
    session_id = existing.session_id
    label = existing.label
    created = false
  else
    session_id, window_id, label = lib.create_labeled_session(label, path)
    created = true
  end
  return {
    session_id = session_id,
    window_id = window_id,
    label = label,
    path = path,
    created = created,
    shown = lib.show_session(ctx, session_id, window_id),
  }
end

rex.action{
  name = "open_project",
  title = "Open Project…",
  description = "Busca un proyecto en ~/Documents/work. Las carpetas que contienen repositorios son organizaciones. Los worktrees no aparecen. Va a su sesión si ya existe y, si no, crea una.",
  category = "Projects",
  keywords = "proyecto project buscar search documents work sesión session abrir",
  args = { name = "string?" },
  run = function(ctx, args)
    local projects = list_projects()
    local path = pick_project(projects, args.name)
    if path == nil then return end
    return enter_project(ctx, path)
  end,
}

rex.bind("ctrl+cmd+o", "open_project")
