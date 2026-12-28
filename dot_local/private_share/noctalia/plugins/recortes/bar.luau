--!nonstrict
-- The whole bar: one full-width layer with three scraps. A scrap is a fixed size column
-- with its PNG and, painted over it (translateY), the row of controls.

local H = 52
local INK, SOFT = "on_surface", "on_surface_variant"
local FONT = "Terminess Nerd Font Propo"
local SINK = "@DEFAULT_AUDIO_SINK@"
local SIDE = 520 -- both sides measure the same, so the center scrap is really centered

local workspaces, windows, focusedId = {}, {}, nil
local volume, muted, online, wifi = 0, false, true, false
local clock = ""

local function niri(...)
	noctalia.runAsync({ "niri", "msg", "action", ... })
end

local function text(s, props)
	props = props or {}
	props.text = s
	props.fontFamily = FONT
	props.fontSize = props.fontSize or 16
	props.color = props.color or INK
	return ui.label(props)
end

local function scrap(key, image, width, content)
	return ui.column({ key = key, width = width, height = H, gap = 0 }, {
		ui.image({ path = `assets/{image}.png`, width = width, height = H, fit = "stretch" }),
		ui.row({ width = width, height = H - 9, translateY = -H, align = "center", justify = "center", gap = 0 }, content),
	})
end

local function shorten(s, max)
	local n = utf8.len(s)
	if n and n > max then
		return s:sub(1, utf8.offset(s, max) - 1) .. "…"
	end
	return s
end

local function activeWorkspace()
	for _, w in workspaces do
		if w.is_focused then
			return w
		end
	end
	return nil
end

-- what a workspace is for, guessed from the app of its active window (lowercase app_id,
-- matched by prefix). A name given in niri wins:
--   niri msg action set-workspace-name "tesis"   /   unset-workspace-name
local PURPOSE = {
	{ "zen", "web" }, { "firefox", "web" }, { "google-chrome", "web" }, { "chromium", "web" }, { "brave", "web" },
	{ "vivaldi", "web" }, { "opera", "web" }, { "microsoft-edge", "web" },
	{ "kitty", "terminal" }, { "discord", "chat" }, { "vesktop", "chat" },
	{ "org.gnome.nautilus", "archivos" }, { "obsidian", "notas" }, { "org.pwmt.zathura", "lectura" },
	{ "feishin", "música" }, { "spotify", "música" }, { "spotifast", "música" }, { "nicotine", "música" }, { "org.nicotine", "música" },
	{ "mpv", "video" }, { "com.obsproject", "grabar" }, { "blender", "3d" },
	{ "steam", "juegos" }, { "heroic", "juegos" }, { "faugus", "juegos" }, { "org.prismlauncher", "juegos" },
}

local function workspaceName(w)
	if w.name then
		return shorten(w.name, 16)
	end
	local win = w.active_window_id and windows[w.active_window_id]
	if not win then
		return "vacío"
	end
	local id = (win.app_id or ""):lower()
	for _, p in PURPOSE do
		if id:sub(1, #p[1]) == p[1] then
			return p[2]
		end
	end
	-- org.foo.Bar -> bar
	return shorten(id:match("([^.]+)$") or "ventana", 16)
end

-- left -----------------------------------------------------------------------------------
local function workspaceScrap()
	local items = {}
	for _, w in workspaces do
		local occupied = w.active_window_id ~= nil
		local children = {
			text(tostring(w.idx), {
				fontWeight = (w.is_active or occupied) and "bold" or "normal",
				color = w.is_urgent and "error" or ((w.is_active or occupied) and INK or "outline_variant"),
			}),
		}
		-- the circle is painted over the number: 28 px cell, 30 px image
		local cell = ui.row({
			key = `ws{w.id}`,
			width = 28,
			height = 28,
			align = "center",
			justify = "center",
			onClick = function() niri("focus-workspace", tostring(w.idx)) end,
		}, children)
		table.insert(items, ui.column({ key = `cell{w.id}`, width = 28, height = 28, gap = 0 }, {
			cell,
			ui.image({ path = "assets/circle.png", width = 28, height = 28, fit = "contain", translateX = 1, translateY = -28, visible = w.is_active }),
		}))
	end
	local need = #items * 28 + 62
	local active = activeWorkspace()
	if active then
		local name = workspaceName(active)
		table.insert(items, ui.box({ key = "gap", width = 10, height = 1, fill = "#00000000" }))
		table.insert(items, text(name, { key = "name", fontWeight = "bold", color = "primary", maxLines = 1 }))
		need += 10 + (utf8.len(name) or #name) * 8
	end
	local width = math.clamp(math.ceil(need / 20) * 20, 120, 520)
	return scrap("ws", `spaces{width}`, width, items)
end

-- center ---------------------------------------------------------------------------------
-- columns of the workspace: { width, tiles = { window... } }, left to right
local function columnsOf(wsId)
	local byCol, order = {}, {}
	for _, win in windows do
		local pos = win.layout and win.layout.pos_in_scrolling_layout
		if win.workspace_id == wsId and pos then
			local c = byCol[pos[1]]
			if not c then
				c = { index = pos[1], width = 0, tiles = {} }
				byCol[pos[1]] = c
				table.insert(order, c)
			end
			c.width = math.max(c.width, win.layout.tile_size[1])
			table.insert(c.tiles, win)
		end
	end
	table.sort(order, function(a, b) return a.index < b.index end)
	for _, c in order do
		table.sort(c.tiles, function(a, b)
			return a.layout.pos_in_scrolling_layout[2] < b.layout.pos_in_scrolling_layout[2]
		end)
	end
	return order
end

-- icon files by app_id: looking them up scans the disk, so each app is asked once
local icons = {}
local function iconOf(appId)
	if icons[appId] == nil then
		icons[appId] = noctalia.appIconPath(appId, 40) or false
	end
	return icons[appId]
end

local MAX_ICONS, MAX_STACK, CARD_H = 12, 6, 34

-- a paper card per column with the icon of every window in it (stacked windows share the
-- card); the focused one is underlined in pencil, the rest are faded
local function cards(cols)
	local items, width, shown, hidden = {}, 0, 0, 0
	for _, c in cols do
		local tiles = {}
		for _, win in c.tiles do
			if shown >= MAX_ICONS or #tiles >= MAX_STACK then
				hidden += 1
				continue
			end
			shown += 1
			local on = win.id == focusedId
			local path = iconOf(win.app_id or "")
			local icon = path and ui.image({ path = path, width = 16, height = 16, fit = "contain", opacity = on and 1 or 0.6 })
				or ui.glyph({ name = "app-window", size = 16, color = INK, opacity = on and 1 or 0.6 })
			table.insert(tiles, ui.column({
				key = `win{win.id}`,
				width = 24,
				height = 27,
				translateY = 4, -- centers the icon on the paper face, the underline hangs below
				gap = 0,
				align = "center",
				onClick = function() niri("focus-window", "--id", tostring(win.id)) end,
			}, {
				ui.box({ width = 24, height = 3, fill = "#00000000" }),
				icon,
				ui.image({ path = "assets/underline.png", width = 24, height = 6, fit = "stretch", visible = on or win.is_urgent == true }),
			}))
		end
		local n = #tiles
		if n > 0 then
			local cw = n * 24 + 10
			table.insert(items, ui.column({ key = `col{c.tiles[1].id}`, width = cw, height = CARD_H, gap = 0, translateY = 2 }, {
				ui.image({ path = `assets/card{n}.png`, width = cw, height = CARD_H, fit = "stretch" }),
				ui.row({ width = cw, height = CARD_H - 4, translateY = -CARD_H, align = "center", justify = "center", gap = 0 }, tiles),
			}))
			width += cw
		end
	end
	if hidden > 0 then
		table.insert(items, text(`+{hidden}`, { key = "more", color = SOFT }))
		width += 28
	end
	return ui.row({ gap = 0, height = CARD_H, align = "center" }, items), width
end

local function centerScrap()
	local ws = activeWorkspace()
	local focused = focusedId and windows[focusedId]
	if not ws or not focused or focused.workspace_id ~= ws.id then
		return ui.spacer({ key = "nomid", width = 1 })
	end
	local title = shorten(focused.title or focused.app_id or "", 40)
	local cols = columnsOf(ws.id)
	local content, mapWidth = {}, 0
	if #cols > 0 then
		local map
		map, mapWidth = cards(cols)
		table.insert(content, map)
		table.insert(content, ui.box({ width = 10, height = 1, fill = "#00000000" }))
	end
	table.insert(content, text(title, { fontWeight = "bold", maxLines = 1, translateY = -1 }))
	-- 8 px per character; the scraps come in steps of 40 px
	local need = mapWidth + 10 + (utf8.len(title) or #title) * 8 + 84
	local width = math.clamp(math.ceil(need / 40) * 40, 160, 720)
	return scrap("mid", `mid{width}`, width, content)
end

-- children painted one over another, all in the same w x h area
local function stack(w, h, props, children)
	props.width, props.height, props.gap = w, h, 0
	local out = {}
	for i, child in children do
		table.insert(out, ui.column({ width = w, height = h, gap = 0, align = "start", translateY = -(i - 1) * h }, { child }))
	end
	return ui.column(props, out)
end

-- right ----------------------------------------------------------------------------------
-- a speaker and five ink strokes, one per 20%; crossed out in pencil when muted
local function volumeMeter()
	local level = math.clamp(math.ceil(volume / 20), 0, 5)
	local strokes = {}
	for i = 1, 5 do
		table.insert(strokes, ui.box({ width = 3, height = 2 + i * 2, fill = i <= level and INK or `{INK}/0.2` }))
	end
	return stack(46, 20, {
		key = "vol",
		onClick = function() noctalia.togglePanel("sleepy/desk:mixer") end,
	}, {
		ui.row({ width = 46, height = 20, gap = 0, align = "center", justify = "center", opacity = muted and 0.5 or 1 }, {
			ui.image({ path = "assets/speaker.png", width = 14, height = 14, fit = "stretch" }),
			ui.box({ width = 5, height = 1, fill = "#00000000" }),
			ui.row({ height = 12, gap = 2, align = "end" }, strokes),
		}),
		ui.image({ path = "assets/strike.png", width = 46, height = 20, fit = "stretch", visible = muted }),
	})
end

local function statusScrap()
	local net = online and (wifi and "wifi" or "network") or "wifi-off"
	return scrap("status", "status", 262, {
		ui.row({ key = "net", height = 28, align = "center", onClick = function()
			noctalia.runAsync({ "noctalia", "msg", "panel-toggle", "control-center", "network" })
		end }, { ui.glyph({ name = net, size = 16, color = online and INK or "error" }) }),
		ui.box({ width = 12, height = 1, fill = "#00000000" }),
		volumeMeter(),
		ui.box({ width = 14, height = 1, fill = "#00000000" }),
		ui.row({ key = "clock", height = 28, align = "center", onClick = function()
			noctalia.runAsync({ "noctalia", "msg", "panel-toggle", "control-center" })
		end }, { text(clock, { fontWeight = "bold" }) }),
	})
end

-- music ----------------------------------------------------------------------------------
local TICK, IDLE_TICK = 200, 1000 -- ms between repaints while playing / otherwise
local PAUSE_KEEP = 60000          -- a paused song stays this long before the scrap goes away
local song, angle, pausedAt = nil, 0, 0

local function cassette()
	-- the tape goes from the left reel to the right one as the song advances
	local p = song.length > 0 and math.clamp(song.position / song.length, 0, 1) or 0.5
	local layers = { ui.image({ path = "assets/cassette.png", width = 40, height = 26, fit = "stretch" }) }
	for i, amount in { 1 - p, p } do
		local cx, cy = i == 1 and 13 or 27, 12
		local d = 8 + 2 * math.floor(amount * 3 + 0.5)
		table.insert(layers, ui.box({ width = d, height = d, radius = d / 2, fill = "#5a4066", translateX = cx - d / 2, translateY = cy - d / 2 }))
		table.insert(layers, ui.image({ path = "assets/hub.png", width = 8, height = 8, fit = "stretch", rotation = angle, translateX = cx - 4, translateY = cy - 4 }))
	end
	return stack(40, 26, {
		key = "tape",
		opacity = song.playing and 1 or 0.6,
		onClick = function() noctalia.runAsync({ "noctalia", "msg", "media", "toggle" }) end,
	}, layers)
end

local function musicScrap()
	if not song then
		return ui.box({ key = "nomusic", width = 1, height = 1, fill = "#00000000" })
	end
	local title = shorten(song.title, 18)
	local need = 40 + 8 + (utf8.len(title) or #title) * 8 + 48
	local width = math.clamp(math.ceil(need / 20) * 20, 120, 260)
	return scrap("music", `music{width}`, width, {
		cassette(),
		ui.box({ width = 8, height = 1, fill = "#00000000" }),
		ui.row({ key = "song", height = 28, align = "center", onClick = function()
			noctalia.togglePanel("sleepy/desk:mixer")
		end }, { text(title, { fontWeight = "bold", color = song.playing and INK or SOFT, maxLines = 1 }) }),
	})
end

-- true when the scrap has to be painted again
local function readSong()
	local p = noctalia.mediaPlayer()
	local before = song
	if not p or p.status == "Stopped" or (p.title or "") == "" then
		song = nil
	else
		local playing = p.status == "Playing"
		if playing then
			pausedAt = 0
			angle = (angle + 24) % 360
		elseif pausedAt == 0 then
			-- paused since before we knew it: only keep songs that were seen playing
			pausedAt = before and noctalia.nowMs() or 1
		end
		if playing or noctalia.nowMs() - pausedAt < PAUSE_KEEP then
			song = { title = p.title, playing = playing, position = p.positionMs or 0, length = p.lengthMs or 0 }
		else
			song = nil
		end
	end
	local playing = song ~= nil and song.playing
	if playing ~= (before ~= nil and before.playing) then
		noctalia.setUpdateInterval(playing and TICK or IDLE_TICK)
	end
	return playing or (song == nil) ~= (before == nil) or (song ~= nil and (before.playing or before.title ~= song.title))
end

local function render()
	layer.render(ui.row({ height = H, align = "start", justify = "space_between", gap = 0, paddingH = 6 }, {
		ui.row({ key = "left", width = SIDE, height = H, align = "start", justify = "start", gap = 0 }, {
			workspaceScrap(),
			ui.image({ key = "daisy", path = "assets/daisy.png", width = 50, height = H, fit = "stretch", translateX = -26 }),
		}),
		centerScrap(),
		ui.row({ key = "right", width = SIDE, height = H, align = "start", justify = "end", gap = 0 }, { musicScrap(), statusScrap() }),
	}))
end

-- niri -----------------------------------------------------------------------------------
local function setWorkspaces(list)
	workspaces = list
	table.sort(workspaces, function(a, b) return a.idx < b.idx end)
end

local handlers = {
	WorkspacesChanged = function(d) setWorkspaces(d.workspaces) end,
	WorkspaceActivated = function(d)
		for _, w in workspaces do
			w.is_active = w.id == d.id
			w.is_focused = d.focused and w.id == d.id
		end
	end,
	WorkspaceActiveWindowChanged = function(d)
		for _, w in workspaces do
			if w.id == d.workspace_id then
				w.active_window_id = d.active_window_id
			end
		end
	end,
	WorkspaceUrgencyChanged = function(d)
		for _, w in workspaces do
			if w.id == d.id then
				w.is_urgent = d.urgent
			end
		end
	end,
	WindowsChanged = function(d)
		windows, focusedId = {}, nil
		for _, w in d.windows do
			windows[w.id] = w
			if w.is_focused then
				focusedId = w.id
			end
		end
	end,
	WindowOpenedOrChanged = function(d)
		windows[d.window.id] = d.window
		if d.window.is_focused then
			focusedId = d.window.id
		elseif focusedId == d.window.id then
			focusedId = nil
		end
	end,
	WindowClosed = function(d)
		windows[d.id] = nil
		if focusedId == d.id then
			focusedId = nil
		end
	end,
	WindowFocusChanged = function(d) focusedId = d.id end,
	WindowUrgencyChanged = function(d)
		if windows[d.id] then
			windows[d.id].is_urgent = d.urgent
		end
	end,
	WindowLayoutsChanged = function(d)
		for _, change in d.changes do
			if windows[change[1]] then
				windows[change[1]].layout = change[2]
			end
		end
	end,
	reset = function() workspaces, windows, focusedId = {}, {}, nil end,
}

noctalia.compositor.subscribe(nil, function(event, data)
	local handle = handlers[event]
	if handle then
		handle(data)
		render()
	end
end)

-- volume and network: event streams, no polling --------------------------------------------
local function readVolume()
	noctalia.runAsync({ "wpctl", "get-volume", SINK }, function(res)
		local v = tonumber((res.stdout or ""):match("Volume:%s*([%d.]+)"))
		if v then
			volume = math.floor(v * 100 + 0.5)
			muted = res.stdout:find("MUTED", 1, true) ~= nil
			render()
		end
	end)
end

local function readNetwork()
	noctalia.runAsync({ "nmcli", "-t", "-f", "TYPE,STATE", "device" }, function(res)
		local out = res.stdout or ""
		wifi = out:find("wifi:connected", 1, true) ~= nil
		online = wifi or out:find("ethernet:connected", 1, true) ~= nil
		render()
	end)
end

-- the runtime ends the streams on reload
noctalia.runStream("exec pactl --client-name=recortes subscribe", function(line)
	if line:find("on sink #", 1, true) or line:find("on server", 1, true) then
		readVolume()
	end
end)
noctalia.runStream("exec nmcli monitor", readNetwork)

function update()
	local now = noctalia.formatTime("{:%a %d  %H:%M}")
	local dirty = readSong()
	if now ~= clock or dirty then
		clock = now
		render()
	end
end

update()
readVolume()
readNetwork()
