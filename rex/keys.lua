-- Move between panes and tabs: Ctrl+B, then a key (tmux prefix, vim motions).
-- Ctrl+B twice sends Ctrl+B to the terminal. Escape cancels a half-typed sequence.

local leader = "ctrl+b>"

rex.bind(leader .. "h", "pane.focus", { direction = "left" })
rex.bind(leader .. "j", "pane.focus", { direction = "down" })
rex.bind(leader .. "k", "pane.focus", { direction = "up" })
rex.bind(leader .. "l", "pane.focus", { direction = "right" })
rex.bind(leader .. "left", "pane.focus", { direction = "left" })
rex.bind(leader .. "down", "pane.focus", { direction = "down" })
rex.bind(leader .. "up", "pane.focus", { direction = "up" })
rex.bind(leader .. "right", "pane.focus", { direction = "right" })
rex.bind(leader .. "o", "pane.focus_next")
rex.bind(leader .. ";", "pane.focus_previous")

rex.bind(leader .. "n", "client.tab.next")
rex.bind(leader .. "p", "client.tab.previous")
rex.bind(leader .. "shift+h", "client.tab.previous")
rex.bind(leader .. "shift+l", "client.tab.next")
rex.bind(leader .. "shift+left", "client.tab.previous")
rex.bind(leader .. "shift+right", "client.tab.next")
rex.bind(leader .. "ctrl+l", "client.navigate.back")
for index = 1, 9 do
  rex.bind(leader .. tostring(index), "client.tab.goto", { index = index })
end
rex.bind(leader .. "0", "client.tab.goto", { index = -1 })

rex.bind(leader .. "ctrl+b", "pane.send_key", { key = "ctrl+b" })

-- tmux-style create/split/close/zoom.
rex.bind(leader .. "c", "client.tab.new")
rex.bind(leader .. "shift+5", "pane.split.right") -- %
rex.bind(leader .. "shift+'", "pane.split.down")  -- "
rex.bind(leader .. "x", "pane.close")
rex.bind(leader .. "z", "pane.zoom")
rex.bind(leader .. "shift+7", "client.tab.close") -- &
rex.bind(leader .. ",", "client.tab.rename")
