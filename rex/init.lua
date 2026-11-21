local dir = debug.getinfo(1, "S").source:match("@(.*/)")
if dir then
  package.path = dir .. "?.lua;" .. package.path
end

local modules = { "lib", "worktrees", "projects", "keys" }
for _, name in ipairs(modules) do
  package.loaded[name] = nil
end

require("worktrees")
require("projects")
require("keys")
