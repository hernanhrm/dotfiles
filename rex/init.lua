local dir = debug.getinfo(1, "S").source:match("@(.*/)")
if dir then
  package.path = dir .. "?.lua;" .. package.path
end

local modules = { "keys" }
for _, name in ipairs(modules) do
  package.loaded[name] = nil
end

require("keys")

-- >>> leaf >>>
-- Managed by `leaf rex install`; `leaf rex uninstall` removes it.
-- plugin: 98438837df986f12
dofile("/Users/hernanreyes/.config/rex/plugins/leaf/init.lua").setup({ bin = { "/opt/homebrew/bin/leaf" } })
-- open: document classic
-- <<< leaf <<<
