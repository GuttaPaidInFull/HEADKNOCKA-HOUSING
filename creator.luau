-- HEADKNOCKA-HOUSING (c) 2026 HEADKNOCKA Scripts (Gutta). Licensed under the HEADKNOCKA Scripts License: see LICENSE. Not to be shared or re-released.
-- HEADKNOCKA-HOUSING (client): the /housingcreator panel (html/). The page asks, the server does
-- everything and reads where you stand itself. Walk mode lets go of the mouse and keyboard so you
-- can walk to a spot: G does the step's "set here", H brings the panel back.

local isOpen, walking = false, false
local current = nil -- the property on the panel (the server's detail)
local walkAct = nil -- {what, a}: what G does in walk mode
local pieces, want = {}, 0
local marks = {}
local fc = nil -- the footprint freecam while it's up (see below)

local function send(action, data)
	local ok, err = SendNUIMessage({ action = action, data = data })
	if ok == false then print("[HEADKNOCKA-HOUSING] page message refused: " .. tostring(err)) end
end

local function ask(what, id, a)
	net.emit("hk_housing:cr", what, id, a)
end

local function has(k)
	return type(input) == "table" and type(input.has_key) == "function" and input.has_key(k)
end
local G, H = has("g") and "g" or nil, has("h") and "h" or nil

-- Rings where the E spots are: doors blue, storage yellow, garage a green arrow its way.
local function clearMarks()
	for id in marks do pcall(marker.clear, id) end
	marks = {}
end

local function drawMarks()
	clearMarks()
	if not (isOpen and current and type(marker) == "table") then return end
	local function put(id, spot)
		if pcall(marker.set, id, spot) then marks[id] = true end
	end
	for i, d in current.doors or {} do
		if i <= 24 then put("hkd" .. i, { x = d.x, y = d.y, z = d.z - 0.95, colour = "blue", scale = 0.8, alpha = 0.7 }) end
	end
	local s = current.storage_at
	if s then put("hks", { x = s.x, y = s.y, z = s.z - 0.95, colour = "yellow", scale = 0.8, alpha = 0.7 }) end
	local g = current.garage
	if g then put("hkg", { x = g.x, y = g.y, z = g.z - 0.5, kind = "chevron", colour = "green", scale = 1.4, rz = g.heading or 0, alpha = 0.8 }) end
	local z = current.zone
	if type(z) == "table" and type(z.points) == "table" then
		for i, q in z.points do
			if i <= 24 then put("hkz" .. i, { x = q.x, y = q.y, z = z.zmin, colour = "blue", scale = 0.5, alpha = 0.55 }) end
		end
	end
end

-- A page can hold the screen and still lose the keyboard (a click, another window): while
-- the panel is up, this side reads the keys too and hands them over. The page only uses
-- them when the browser itself didn't get the key (as XEL's pages do).
local typing = false
local function setTyping(on)
	if typing == on then return end
	typing = on
	pcall(SetNuiFocusKeepInput, on)
	pcall(input.capture, on) -- the game gets no keys meanwhile
	pcall(input.text, on)
end

local function focus(on)
	SetNuiFocus(on, on)
	setTyping(on)
end

local function open(id)
	if not isOpen then
		isOpen = true
		send("open", {})
	end
	walking = false
	focus(true)
	send("walk", false)
	ask("list", id)
end

local function close()
	if not isOpen then return end
	if fc then fc = nil; pcall(camera.clear, 0) end
	isOpen, walking, current = false, false, nil
	focus(false)
	send("close")
	clearMarks()
end

net.on("hk_housing:cr_open", function(id)
	open(type(id) == "string" and id or nil)
end)

net.on("hk_housing:cr_list", function(i, n, list)
	if type(i) ~= "number" or type(list) ~= "table" then return end
	if i == 1 then pieces = {} end
	want = n
	pieces[i] = list
	local have = 0
	for _ in pieces do have += 1 end
	if have < want then return end
	for k = 1, want do
		send("list", { i = k, n = want, list = pieces[k] or {} })
	end
	pieces = {}
end)

net.on("hk_housing:cr_prop", function(p)
	current = type(p) == "table" and p or nil
	send("prop", current or false)
	drawMarks()
end)

---------------------------------------------------------------------------
-- Footprint freecam: fly over the house (WASD, Q/E, Shift; look with right-drag on the page),
-- click each outside corner; Backspace takes one back, PgUp/PgDn the ceiling, Enter saves, Esc leaves.
-- The world only loads around the player, so the camera stays within REACH metres of them.
---------------------------------------------------------------------------
local REACH = 80
local fcOutline -- below
fc = nil -- {x,y,z,heading,pitch,fov, pts = {{x,y,z}}, ceil, keys = {}, pending = {}}

local function fcCorners()
	if not fc then return end
	for i = 1, 24 do
		local id = "hkfc" .. i
		local q = fc.pts[i]
		if q then
			if pcall(marker.set, id, { x = q.x, y = q.y, z = q.z, colour = i == #fc.pts and "yellow" or "blue", scale = 0.7, alpha = 0.85 }) then marks[id] = true end
		elseif marks[id] then
			pcall(marker.clear, id)
			marks[id] = nil
		end
	end
end

-- Where our player stands (FasterMP: no PlayerPedId/GetEntityCoords in a native resource).
local function myPos()
	local m = me and me()
	local p = m and player(m.id)
	return p and p.pos or nil
end

-- Every corner sits on one floor: the footprint's (fc.plane). An apartment on the 3rd floor is
-- made standing on the 3rd floor, or moved there with Home/End.
local function floorOf()
	return fc.plane
end

local BELOW = 0.5 -- the saved zone starts this far under the floor (not into the unit below)

local function area()
	local a, n = 0, #fc.pts
	for i = 1, n do
		local p, q = fc.pts[i], fc.pts[i % n + 1]
		a += p.x * q.y - q.x * p.y
	end
	return math.abs(a) / 2
end

local function fcInfo()
	local lo = floorOf()
	send("fc", { n = #fc.pts, floor = lo, ceil = lo and (lo + fc.ceil) or nil, high = fc.ceil, area = #fc.pts >= 3 and math.floor(area()) or nil })
end

local function dirOf(h, p)
	local rh, rp = math.rad(h), math.rad(p)
	return { x = -math.sin(rh) * math.cos(rp), y = math.cos(rh) * math.cos(rp), z = math.sin(rp) }
end

local function fcStart()
	local c = camera.get()
	if not c then return false end
	local z = current and current.zone
	fc = { x = c.x, y = c.y, z = c.z + 14, heading = c.heading, pitch = -55, fov = 60, pts = {}, ceil = 8, keys = {}, pending = {} }
	-- Clicks land on a flat floor at this height (FasterMP has no ray that hits the ground):
	-- the saved footprint's floor, or about where the player's feet are.
	local here = myPos()
	fc.plane = (here and here.z - 1.0) or (c.z - 1.6)
	if type(z) == "table" and type(z.points) == "table" then
		fc.plane = z.zmin + BELOW
		for _, q in z.points do table.insert(fc.pts, { x = q.x, y = q.y, z = fc.plane }) end
		fc.ceil = math.max(2, (z.zmax or z.zmin + 8) - fc.plane)
	end
	fcCorners()
	fcInfo()
	return true
end

local function fcStop(save_)
	if not fc then return end
	if save_ and current then
		if #fc.pts < 3 then
			ui.notify("A footprint needs at least 3 corners.", 2500)
			return
		end
		local pts = {}
		for _, q in fc.pts do table.insert(pts, { x = q.x, y = q.y }) end
		local lo = floorOf()
		ask("zone", current.id, { points = pts, zmin = lo - BELOW, zmax = lo + fc.ceil })
	end
	fc = nil
	pcall(camera.clear, 400)
	drawMarks()
	walking = false
	focus(true)
	send("fc", false)
	send("walk", false)
end

local function fcKey(k)
	return (fc and fc.keys[k]) or (has(k) and input.down(k))
end

-- The outline between the corners, drawn by the page: each corner as seen by the freecam,
-- in screen units of the camera's height (x is divided by the page's own aspect there).
local lastOutline = ""
fcOutline = function()
	if not fc then return end
	local fwd = dirOf(fc.heading, fc.pitch)
	local rh = math.rad(fc.heading)
	local right = { x = math.cos(rh), y = math.sin(rh), z = 0 }
	local up = {
		x = right.y * fwd.z - right.z * fwd.y,
		y = right.z * fwd.x - right.x * fwd.z,
		z = right.x * fwd.y - right.y * fwd.x,
	}
	local t = math.tan(math.rad(fc.fov) / 2)
	local out = {}
	for _, q in fc.pts do
		local rx, ry, rz = q.x - fc.x, q.y - fc.y, q.z - fc.z
		local depth = rx * fwd.x + ry * fwd.y + rz * fwd.z
		if depth > 0.2 then
			local sx = (rx * right.x + ry * right.y + rz * right.z) / depth / t
			local sy = (rx * up.x + ry * up.y + rz * up.z) / depth / t
			table.insert(out, { math.floor(sx * 1000 + 0.5) / 1000, math.floor(sy * 1000 + 0.5) / 1000 })
		else
			table.insert(out, false) -- behind the camera
		end
	end
	local key = json.encode(out)
	if key ~= lastOutline then
		lastOutline = key
		send("fcpts", out)
	end
end

local function fcTick(dt)
	local speed = (fcKey("shift") and 30 or 10) * dt
	local f = dirOf(fc.heading, 0)
	local rx, ry = f.y, -f.x -- right of the heading
	local mx, my, mz = 0, 0, 0
	if fcKey("w") then mx += f.x; my += f.y end
	if fcKey("s") then mx -= f.x; my -= f.y end
	if fcKey("d") then mx += rx; my += ry end
	if fcKey("a") then mx -= rx; my -= ry end
	if fcKey("e") then mz += 1 end
	if fcKey("q") then mz -= 1 end
	fc.x += mx * speed; fc.y += my * speed; fc.z += mz * speed
	-- stay near the player: the world isn't loaded further away
	local c = myPos()
	if c then
		local dx, dy = fc.x - c.x, fc.y - c.y
		local d = math.sqrt(dx * dx + dy * dy)
		if d > REACH then fc.x, fc.y = c.x + dx / d * REACH, c.y + dy / d * REACH end
		fc.z = math.max(c.z - 30, math.min(c.z + 80, fc.z))
	end
	local d = dirOf(fc.heading, fc.pitch)
	camera.set({ x = fc.x, y = fc.y, z = fc.z }, { x = fc.x + d.x * 10, y = fc.y + d.y * 10, z = fc.z + d.z * 10 }, fc.fov, 0)
	fcOutline()
end

local function fcClick(u, v, aspect)
	if not fc then return end
	local fwd = dirOf(fc.heading, fc.pitch)
	local rh = math.rad(fc.heading)
	local right = { x = math.cos(rh), y = math.sin(rh), z = 0 }
	local up = { -- right x forward
		x = right.y * fwd.z - right.z * fwd.y,
		y = right.z * fwd.x - right.x * fwd.z,
		z = right.x * fwd.y - right.y * fwd.x,
	}
	local t = math.tan(math.rad(fc.fov) / 2)
	local sx, sy = (2 * u - 1) * t * aspect, (1 - 2 * v) * t
	local dx, dy, dz = fwd.x + right.x * sx + up.x * sy, fwd.y + right.y * sx + up.y * sy, fwd.z + right.z * sx + up.z * sy
	if #fc.pts >= 24 then
		ui.notify("24 corners at most.", 2000)
		return
	end
	-- A FasterMP with world.raycast finds the ground or roof under the mouse itself.
	if type(world) == "table" and type(world.raycast) == "function" then
		local len = math.sqrt(dx * dx + dy * dy + dz * dz)
		local ok, hit = pcall(world.raycast, { x = fc.x, y = fc.y, z = fc.z },
			{ x = fc.x + dx / len * 400, y = fc.y + dy / len * 400, z = fc.z + dz / len * 400 })
		if ok and type(hit) == "table" and tonumber(hit.x) then
			table.insert(fc.pts, { x = hit.x, y = hit.y, z = fc.plane })
			fcCorners()
			fcInfo()
			return
		end
	end
	-- Otherwise: where the click's line meets the floor height.
	if dz > -0.001 then
		ui.notify("Point the camera down at the ground to place a corner.", 2000)
		return
	end
	local t = (fc.plane - fc.z) / dz
	if t <= 0 or t * math.sqrt(dx * dx + dy * dy + dz * dz) > 400 then
		ui.notify("That's too far: fly closer.", 2000)
		return
	end
	if #fc.pts >= 24 then
		ui.notify("24 corners at most.", 2000)
		return
	end
	table.insert(fc.pts, { x = fc.x + dx * t, y = fc.y + dy * t, z = fc.plane })
	fcCorners()
	fcInfo()
end

RegisterNUICallback("fc_start", function(_, cb)
	if not current then return cb({ ok = false }) end
	local ok = fcStart()
	if ok then
		walking = true -- the panel's tick hands no text meanwhile
		fcInfo()
	end
	cb({ ok = ok })
end)
RegisterNUICallback("fc_keys", function(d, cb)
	if fc and type(d) == "table" then fc.keys = d end
	cb({ ok = true })
end)
RegisterNUICallback("fc_look", function(d, cb)
	if fc and type(d) == "table" then
		fc.heading = (fc.heading - (tonumber(d.dx) or 0) * 0.15) % 360
		fc.pitch = math.max(-89, math.min(60, fc.pitch - (tonumber(d.dy) or 0) * 0.15))
	end
	cb({ ok = true })
end)
RegisterNUICallback("fc_click", function(d, cb)
	if type(d) == "table" then fcClick(tonumber(d.u) or 0.5, tonumber(d.v) or 0.5, tonumber(d.aspect) or 16 / 9) end
	cb({ ok = true })
end)
local lastAct, lastAt = nil, 0
local function fcAct(k)
	if not fc then return end
	local t = now()
	if k == lastAct and t - lastAt < 0.2 then return end -- the page and the game both saw it
	lastAct, lastAt = k, t
	if k == "floorup" or k == "floordown" or k == "storeyup" or k == "storeydown" then
		local step = (k == "floorup" and 0.5) or (k == "floordown" and -0.5) or (k == "storeyup" and 3) or -3
		fc.plane += step
		for _, q in fc.pts do q.z = fc.plane end
		fcCorners()
		fcInfo()
		return
	end
	if k == "back" then
		table.remove(fc.pts)
		fcCorners()
		fcInfo()
	elseif k == "up" then
		fc.ceil = math.min(60, fc.ceil + 1); fcInfo()
	elseif k == "down" then
		fc.ceil = math.max(2, fc.ceil - 1); fcInfo()
	elseif k == "save" then
		fcStop(true)
	elseif k == "leave" then
		fcStop(false)
	end
end

-- The keys, read by the game too: the page doesn't always get them.
local FCKEYS = {
	{ "backspace", "back" }, { "delete", "back" }, { "pageup", "up" }, { "pagedown", "down" },
	{ "home", "floorup" }, { "end", "floordown" }, { "rbracket", "floorup" }, { "lbracket", "floordown" },
	{ "return", "save" }, { "enter", "save" }, { "esc", "leave" }, { "escape", "leave" },
}
local function fcKeysTick()
	for _, pair in FCKEYS do
		if has(pair[1]) and input.pressed(pair[1]) then
			local a = pair[2]
			if (a == "floorup" or a == "floordown") and has("shift") and input.down("shift") then
				a = a == "floorup" and "storeyup" or "storeydown"
			end
			fcAct(a)
			if not fc then return end
		end
	end
end

RegisterNUICallback("fc_key", function(d, cb)
	if fc and type(d) == "table" and type(d.k) == "string" then fcAct(d.k) end
	cb({ ok = true })
end)

-- Doors around the player, for the doors step (a FasterMP with door.near; else doorprobe by hand).
RegisterNUICallback("door_near", function(_, cb)
	if type(door) ~= "table" or type(door.near) ~= "function" then
		return cb({ ok = false, why = "This FasterMP can't list doors yet (it comes with the BUILD-XELBRIDGE build): use doorprobe 5 in F9." })
	end
	local ok, list, why = pcall(door.near, 6)
	if not ok then return cb({ ok = false, why = tostring(list) }) end
	if not list then return cb({ ok = false, why = "The game's doors couldn't be read: " .. tostring(why) }) end
	local out = {}
	for _, d in list do
		table.insert(out, { id = d.id, distance = math.floor((d.distance or 0) * 10 + 0.5) / 10 })
	end
	cb({ ok = true, doors = out })
end)

-- From the page
RegisterNUICallback("ask", function(d, cb)
	if type(d) == "table" and type(d.what) == "string" then
		ask(d.what, type(d.id) == "string" and d.id or nil, d.a)
	end
	cb({ ok = true })
end)

RegisterNUICallback("walk", function(d, cb)
	walking = true
	walkAct = type(d) == "table" and type(d.what) == "string" and { what = d.what, a = d.a } or nil
	focus(false)
	send("walk", true)
	cb({ ok = true, g = G ~= nil, h = H ~= nil })
end)

RegisterNUICallback("close", function(_, cb)
	close()
	cb({ ok = true })
end)

local HANDED = { "left", "right", "home", "end", "delete" }
local lastTick = nil
on("tick", function()
	if fc then
		local t = now()
		local dt = lastTick and math.min(0.1, t - lastTick) or 0.016
		lastTick = t
		pcall(fcTick, dt)
		pcall(fcKeysTick)
		return
	end
	lastTick = nil
	if typing and isOpen and not walking then
		local text, keys = input.typed(), {}
		for _, k in HANDED do
			if has(k) and input.pressed(k) then table.insert(keys, k) end
		end
		if text ~= "" or #keys > 0 then send("typed", { text = text, keys = keys }) end
		return
	end
	if not (isOpen and walking) then return end
	if input.overlay_busy() then return end
	if H and input.pressed(H) then
		walking = false
		focus(true)
		send("walk", false)
		return
	end
	if G and input.pressed(G) and walkAct and current then
		ask(walkAct.what, current.id, walkAct.a)
	end
end)

on("resource_stopping", function()
	close()
end)
