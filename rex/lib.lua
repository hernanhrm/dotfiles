local M = {}

M.TERMINAL = "com.superlogical.terminal"
M.SHELL = "com.superlogical.terminal.shell"

function M.fail(message)
  error(message, 0)
end

function M.file_url_to_path(url)
  if url == nil or url == "" then return nil end
  if url:sub(1, 7) ~= "file://" then return url end
  local path = url:sub(8):match("^[^/]*(/.*)$")
  if path == nil then return nil end
  return (path:gsub("%%(%x%x)", function(hex)
    return string.char(tonumber(hex, 16))
  end))
end

function M.basename(path)
  return path:match("([^/]+)$") or path
end

function M.shorten(path)
  local home = os.getenv("HOME")
  if home and home ~= "" and (path == home or path:sub(1, #home + 1) == home .. "/") then
    return "~" .. path:sub(#home + 1)
  end
  return path
end

function M.clamp(value, limit)
  if #value <= limit then return value end
  return value:sub(1, limit - 1) .. "…"
end

function M.trim(value)
  return (value:gsub("^%s+", ""):gsub("%s+$", ""))
end

function M.expand_user(path)
  local home = os.getenv("HOME")
  if home == nil or home == "" then return path end
  if path == "~" then return home end
  if path:sub(1, 2) == "~/" then return home .. path:sub(2) end
  return path
end

function M.canonical(path)
  if path == nil or path == "" then return nil end
  local result = rex.exec({
    "/bin/sh", "-c", "cd -- \"$1\" && pwd -P", "sh", path,
  }, { timeout = 5 })
  if result and result.ok then
    return result.stdout:gsub("%s+$", "")
  end
  return path
end

function M.is_inside(path, root)
  if path == nil or root == nil or path == "" or root == "" then return false end
  if path == root then return true end
  local prefix = root
  if prefix:sub(-1) ~= "/" then prefix = prefix .. "/" end
  return path:sub(1, #prefix) == prefix
end

function M.git(cwd, ...)
  local argv = { "git", "-C", cwd }
  for i = 1, select("#", ...) do argv[#argv + 1] = select(i, ...) end
  local result, err = rex.exec(argv, { timeout = 15 })
  if result == nil then M.fail(err or "no se pudo ejecutar git") end
  return result
end

function M.pane_dir(ctx)
  if ctx.block_id == nil then
    M.fail("enfoca un panel de terminal")
  end
  local proc, proc_err = rex.block.call(M.TERMINAL, "process", { block_id = ctx.block_id })
  if proc == nil then M.fail(proc_err or "este panel no es una terminal") end

  local cwd = proc.foreground and proc.foreground.cwd
  if cwd == nil or cwd == "" then
    local pwd, pwd_err = rex.block.call(M.TERMINAL, "pwd", { block_id = ctx.block_id })
    if pwd == nil then M.fail(pwd_err or "este panel no tiene directorio de trabajo") end
    cwd = M.file_url_to_path(pwd.pwd)
  end
  if cwd == nil or cwd == "" then
    M.fail("este panel no tiene directorio de trabajo")
  end
  return cwd
end

function M.block_cwd(block_id)
  local proc = rex.block.call(M.TERMINAL, "process", { block_id = block_id })
  local cwd = proc and proc.foreground and proc.foreground.cwd
  if cwd == nil or cwd == "" then
    local ancestors = proc and proc.ancestors or {}
    for _, ancestor in ipairs(ancestors) do
      if ancestor.cwd and ancestor.cwd ~= "" then
        cwd = ancestor.cwd
        break
      end
    end
  end
  if cwd == nil or cwd == "" then
    local pwd = rex.block.call(M.TERMINAL, "pwd", { block_id = block_id })
    cwd = pwd and M.file_url_to_path(pwd.pwd)
  end
  return M.canonical(cwd)
end

function M.session_index()
  local listed, err = rex.call("session.list", {})
  if listed == nil then M.fail(err or "no se pudieron listar las sesiones") end

  local index = {}
  for _, session in ipairs(listed.sessions or {}) do
    local cwds = {}
    local blocks = rex.call("session.list_blocks", { session_id = session.session_id })
    for _, block in ipairs((blocks and blocks.blocks) or {}) do
      if block.creator_name == M.TERMINAL or block.flavor == M.SHELL then
        local cwd = M.block_cwd(block.block_id)
        if cwd and cwd ~= "" then cwds[#cwds + 1] = cwd end
      end
    end
    index[#index + 1] = {
      session_id = session.session_id,
      label = session.label,
      cwds = cwds,
    }
  end
  return index
end

function M.match_session(index, root, wanted)
  root = M.canonical(root) or root
  local by_cwd = nil
  local by_label = nil
  for _, session in ipairs(index) do
    if wanted and session.label == wanted and by_label == nil then
      by_label = {
        session_id = session.session_id,
        label = session.label,
      }
    end
    local found = false
    for _, cwd in ipairs(session.cwds) do
      if M.is_inside(cwd, root) then
        found = true
        break
      end
    end
    if found then
      local match = {
        session_id = session.session_id,
        label = session.label,
      }
      if session.label == wanted then return match end
      if by_cwd == nil then by_cwd = match end
    end
  end
  return by_cwd or by_label
end

function M.create_labeled_session(label, cwd)
  local created, err = rex.call("session.create", {
    label = label,
    initial_windows = {
      {
        window_label = "Terminal",
        layout = rex.layout.block{
          flavor = M.SHELL,
          options = { cwd = cwd },
        },
      },
    },
  })
  if created == nil then M.fail(err or "no se pudo crear la sesión") end
  local window = created.initial_windows and created.initial_windows[1]
  return created.session_id, window and window.window_id, label
end

function M.show_session(ctx, session_id, window_id)
  if ctx.client_id == nil then return false end
  local args = { session_id = session_id }
  if window_id ~= nil then args.window_id = window_id end
  rex.client.queue("session.select", args)
  return true
end

return M
