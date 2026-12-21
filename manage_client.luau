-- HEADKNOCKA-HOUSING (c) 2026 HEADKNOCKA Scripts (Gutta). Licensed under the HEADKNOCKA Scripts License: see LICENSE. Not to be shared or re-released.
-- HEADKNOCKA-HOUSING (client): Manage property, Decorate mode, lamps, maids and the interior
-- cleaner. The page (html/manage.js) shows it; the server (manage.luau) checks and keeps it.

local MG = nil -- the house on the page (server data) while the page is up
local decor = nil -- Decorate mode: { hold?, hover?, sel?, dz, panel }
local focused = false
local lit = {} -- lamp list from the server
local litOn = {} -- light ids this game draws now
local hides = {} -- house -> list (the cleaner's hidden parts)
local hidOn = {} -- hide ids this game keeps now
local maids = {} -- house id -> visit

local function send(action, data)
	local ok, err = SendNUIMessage({ action = action, data = data })
	if ok == false then print("[HEADKNOCKA-HOUSING] page message refused: " .. tostring(err)) end
end

local function has(k)
	return type(input) == "table" and type(input.has_key) == "function" and input.has_key(k)
end

local function ask(what, a)
	if MG then net.emit("hk_housing:mgdo", what, MG.id, a) end
end

local function focus(on)
	if focused == on then return end
	focused = on
	SetNuiFocus(on, on)
	pcall(SetNuiFocusKeepInput, false)
	pcall(input.capture, on)
	pcall(input.text, on)
end

local function myPos()
	local m = me and me()
	local p = m and player(m.id)
	return p and p.pos
end

local function dirOf(h, p)
	local rh, rp = math.rad(h), math.rad(p)
	return { x = -math.sin(rh) * math.cos(rp), y = math.cos(rh) * math.cos(rp), z = math.sin(rp) }
end

local function inside(zone, x, y, z)
	local pts = zone and zone.points
	if type(pts) ~= "table" or #pts < 3 then return false end
	if zone.zmin and z < zone.zmin - 1 then return false end
	if zone.zmax and z > zone.zmax + 1 then return false end
	local hit, j = false, #pts
	for i = 1, #pts do
		local a, b = pts[i], pts[j]
		if ((a.y > y) ~= (b.y > y)) and (x < (b.x - a.x) * (y - a.y) / (b.y - a.y) + a.x) then hit = not hit end
		j = i
	end
	return hit
end

---------------------------------------------------------------------------
-- Decorate mode
---------------------------------------------------------------------------

-- The real model where it would go (server prop, not solid), sent at most 4 times a second
-- and only when it moved or turned.
local pvLast, pvAt = 0, nil
local function preview(item, at, h)
	if not MG then return end
	if not item then
		if pvAt then net.emit("hk_housing:pv", MG.id, nil) end
		pvAt = nil
		return
	end
	local t = now()
	if t - pvLast < 0.25 then return end
	if pvAt and pvAt.i == item and math.abs(pvAt.h - h) < 0.5 and (pvAt.x - at.x) ^ 2 + (pvAt.y - at.y) ^ 2 + (pvAt.z - at.z) ^ 2 < 0.01 then return end
	pvLast = t
	pvAt = { i = item, x = at.x, y = at.y, z = at.z, h = h }
	net.emit("hk_housing:pv", MG.id, { i = item, x = at.x, y = at.y, z = at.z, h = h })
end

local function clearMarks()
	pcall(marker.clear, "hkdec")
	pcall(marker.clear, "hkdec2")
end

local function pieceById(fid)
	for _, f in (MG and MG.placed) or {} do
		if f.id == fid then return f end
	end
	return nil
end

local function stopDecor()
	if not decor then return end
	if decor.hold and decor.hold.fid then ask("ungrab") end
	preview(nil)
	decor = nil
	clearMarks()
	focus(false)
	send("mg_decor", false)
end

local function startDecor()
	if not MG then return end
	decor = { dz = 0 }
	focus(false)
	send("mg_decor", true)
end

-- Where the held piece goes: what the camera looks at (world.raycast, dev build), else the
-- floor you stand on, where the view meets it.
local function aimPoint(c, dir, dz, free)
	local here = myPos()
	if type(world) == "table" and type(world.raycast) == "function" then
		local far = { x = c.x + dir.x * 15, y = c.y + dir.y * 15, z = c.z + dir.z * 15 }
		local ok, hit = pcall(world.raycast, { x = c.x, y = c.y, z = c.z }, far)
		if ok and type(hit) == "table" and type(hit.x) == "number" then
			return { x = hit.x, y = hit.y, z = hit.z + dz }
		end
	end
	if free then
		-- a light switch: where the view is 2.5 m out (on the dev build, where it hits the ceiling or wall)
		return { x = c.x + dir.x * 2.5, y = c.y + dir.y * 2.5, z = c.z + dir.z * 2.5 + dz }
	end
	if not here then return nil end
	local floor = here.z - 0.95
	local t = 3
	if dir.z < -0.05 then t = math.clamp((floor - c.z) / dir.z, 0.5, 12) end
	return { x = c.x + dir.x * t, y = c.y + dir.y * t, z = floor + dz }
end

-- The piece nearest the middle of the view, within 10 m and 12 degrees.
local function hovered(c, dir)
	local best, bestCos = nil, math.cos(math.rad(12))
	for _, f in (MG and MG.placed) or {} do
		local rx, ry, rz = f.x - c.x, f.y - c.y, (f.z + 0.4) - c.z
		local d = math.sqrt(rx * rx + ry * ry + rz * rz)
		if d > 0.3 and d < 10 then
			local cosA = (rx * dir.x + ry * dir.y + rz * dir.z) / d
			if cosA > bestCos then best, bestCos = f, cosA end
		end
	end
	return best
end

-- Where a spot is on the screen (units of the screen's height from its middle, as the creator's freecam).
local function project(c, dir, p)
	local rh = math.rad(c.heading)
	local right = { x = math.cos(rh), y = math.sin(rh), z = 0 }
	local up = { x = right.y * dir.z - right.z * dir.y, y = right.z * dir.x - right.x * dir.z, z = right.x * dir.y - right.y * dir.x }
	local t = math.tan(math.rad(c.fov or 50) / 2)
	local rx, ry, rz = p.x - c.x, p.y - c.y, p.z - c.z
	local depth = rx * dir.x + ry * dir.y + rz * dir.z
	if depth < 0.2 then return false end
	return { math.floor((rx * right.x + ry * right.y) / depth / t * 1000) / 1000, math.floor((rx * up.x + ry * up.y + rz * up.z) / depth / t * 1000) / 1000 }
end

local lastHud = ""
local function hud(c, dir, at, h, name, mode, price)
	local g = nil
	if at then
		local rh = math.rad(h or 0)
		local o = project(c, dir, at)
		local ax = project(c, dir, { x = at.x + math.cos(rh) * 0.8, y = at.y + math.sin(rh) * 0.8, z = at.z })
		local ay = project(c, dir, { x = at.x - math.sin(rh) * 0.8, y = at.y + math.cos(rh) * 0.8, z = at.z })
		local az = project(c, dir, { x = at.x, y = at.y, z = at.z + 0.8 })
		if o then g = { o = o, x = ax, y = ay, z = az } end
	end
	local data = { name = name, mode = mode, price = price, h = h and math.floor(h + 0.5) or nil, g = g,
		placed = MG and #MG.placed or 0, max = MG and MG.max or 60, store = MG and MG.stock or {} }
	local key = json.encode(data)
	if key ~= lastHud then
		lastHud = key
		send("mg_hud", data)
	end
end

local function dropHeld()
	local h = decor and decor.hold
	if not h or not h.at then return end
	if h.sw then
		ask("addlight", { x = h.at.x, y = h.at.y, z = h.at.z })
	elseif h.fid then
		ask("move", { f = h.fid, x = h.at.x, y = h.at.y, z = h.at.z, h = h.h })
	elseif h.buy then
		ask("pvbuy", { i = h.item, x = h.at.x, y = h.at.y, z = h.at.z, h = h.h })
	else
		ask("place", { i = h.item, x = h.at.x, y = h.at.y, z = h.at.z, h = h.h })
	end
	pvAt = nil -- the server takes the preview down with the real one
	decor.sel = h.fid
	decor.hold = nil
end

local function decorKeys()
	if input.overlay_busy() then return end
	local held = decor.hold
	if has("g") and input.pressed("g") then
		if held then dropHeld()
		elseif decor.hover then
			local f = decor.hover
			decor.hold = { fid = f.id, item = f.i, name = f.n, h = f.h or 0 }
			decor.dz = 0
			ask("grab", f.id)
		end
	end
	local step = (has("shift") and input.down("shift")) and 1 or 15
	local target = held or (decor.hover and decor.hover) or nil
	if (has("z") and input.pressed("z")) or (has("x") and input.pressed("x")) then
		local sign = (has("z") and input.pressed("z")) and -1 or 1
		if held then held.h = (held.h + sign * step) % 360
		elseif target then ask("move", { f = target.id, x = target.x, y = target.y, z = target.z, h = ((target.h or 0) + sign * step) % 360 }) end
	end
	if has("pageup") and input.pressed("pageup") then decor.dz += 0.05 end
	if has("pagedown") and input.pressed("pagedown") then decor.dz -= 0.05 end
	if has("backspace") and input.pressed("backspace") then
		-- a carried piece goes back where it stood; one from storage or the shop is put away
		if held and held.fid then ask("ungrab"); decor.hold = nil; pvAt = nil
		elseif held then preview(nil); decor.hold = nil
		elseif decor.hover then ask("store", decor.hover.id) end
	end
	if has("delete") and input.pressed("delete") and held and held.fid then
		ask("store", held.fid); decor.hold = nil; pvAt = nil
	end
	if has("h") and input.pressed("h") then
		decor.sel = (held and held.fid) or (decor.hover and decor.hover.id) or decor.sel
		focus(true)
		send("mg_panel", { sel = decor.sel })
	end
end

local function decorTick()
	local c = camera.get()
	if not c then return end
	local dir = dirOf(c.heading, c.pitch)
	if focused then
		-- the panel is up: the selected piece keeps its marker and arrows
		local f = decor.hold or pieceById(decor.sel)
		local at = f and (f.at or { x = f.x, y = f.y, z = f.z })
		if at then hud(c, dir, at, f.h, f.name or f.n, "panel") end
		return
	end
	decorKeys()
	if not decor then return end
	local held = decor.hold
	if held then
		local at = aimPoint(c, dir, decor.dz, held.sw)
		held.at = at
		if at then
			local ok = not MG.zone or inside(MG.zone, at.x, at.y, at.z)
			-- the piece itself shows there; a small ring says whether the spot is in the house
			pcall(marker.set, "hkdec", { x = at.x, y = at.y, z = at.z + 0.03, colour = ok and "blue" or "red", scale = 0.35, alpha = 0.6 })
			pcall(marker.clear, "hkdec2")
			if held.sw then
				pcall(marker.set, "hkdec", { x = at.x, y = at.y, z = at.z, colour = "yellow", scale = 0.3, alpha = 0.9 })
			else
				preview(held.item, at, held.h)
			end
		end
		hud(c, dir, at, held.h, held.name, held.sw and "sw" or held.buy and "buy" or "hold", held.buy)
	else
		pcall(marker.clear, "hkdec")
		local f = hovered(c, dir)
		decor.hover = f
		if f then
			pcall(marker.set, "hkdec2", { x = f.x, y = f.y, z = f.z + 0.02, colour = "yellow", scale = 0.9, alpha = 0.6 })
			hud(c, dir, { x = f.x, y = f.y, z = f.z }, f.h, f.n, "hover")
		else
			pcall(marker.clear, "hkdec2")
			hud(c, dir, nil, nil, nil, "look")
		end
	end
end

---------------------------------------------------------------------------
-- From the server
---------------------------------------------------------------------------

net.on("hk_housing:mg", function(kind, data)
	if type(data) ~= "table" then return end
	data.placed = type(data.placed) == "table" and data.placed or {}
	data.stock = type(data.stock) == "table" and data.stock or {}
	MG = data
	if kind == "open" then
		focus(true)
		send("mg_open", data)
	elseif kind == "decorate" then
		send("mg_data", data)
		startDecor()
	else
		send("mg_data", data)
		if decor and decor.sel and not pieceById(decor.sel) then decor.sel = nil end
	end
end)

---------------------------------------------------------------------------
-- From the page
---------------------------------------------------------------------------

local ASK = { buy = true, store = true, sell = true, sellstock = true, dup = true, light = true, rename = true, spot = true,
	keydecor = true, lockall = true, keys = true, sellhouse = true, maid = true, maidhome = true, hide = true, move = true,
	hideadd = true, unhide = true }

RegisterNUICallback("mg_do", function(d, cb)
	if type(d) == "table" and type(d.what) == "string" and ASK[d.what] then
		ask(d.what, d.a)
		if d.what == "sellhouse" or d.what == "keys" then
			focus(false)
			send("mg_close", true)
		end
	end
	cb({ ok = true })
end)

RegisterNUICallback("mg_close", function(_, cb)
	if decor then
		-- from the panel back to walking around with the piece
		focus(false)
		send("mg_panel", false)
	else
		if look then look = nil; preview(nil); pcall(camera.clear, 300) end
		focus(false)
		send("mg_close", true)
		if MG then net.emit("hk_housing:mgdo", "close", MG.id) end
		MG = nil
	end
	cb({ ok = true })
end)

RegisterNUICallback("mg_decorate", function(_, cb)
	startDecor()
	cb({ ok = true })
end)

RegisterNUICallback("mg_done", function(_, cb)
	stopDecor()
	if MG then
		focus(true)
		send("mg_open", MG)
	end
	cb({ ok = true })
end)

-- Take a piece out of storage (or the shop's "Buy & place"): it follows where you look until G.
RegisterNUICallback("mg_hold", function(d, cb)
	if type(d) == "table" and type(d.i) == "string" then
		if not decor then startDecor() end
		if decor.hold and decor.hold.fid then ask("ungrab") end
		decor.hold = { item = d.i, name = d.n, h = 0, buy = tonumber(d.buy), sw = d.sw == true }
		decor.dz = 0
		focus(false)
		send("mg_panel", false)
	end
	cb({ ok = true })
end)

-- Fine tune from the panel: dx/dy along the camera's view (forward, right), dz up, dh degrees.
RegisterNUICallback("mg_nudge", function(d, cb)
	cb({ ok = true })
	if not decor or type(d) ~= "table" then return end
	local c = camera.get()
	local rh = math.rad(c and c.heading or 0)
	local fx, fy = -math.sin(rh), math.cos(rh)
	local rx, ry = math.cos(rh), math.sin(rh)
	local a, b, up, turn = tonumber(d.f) or 0, tonumber(d.r) or 0, tonumber(d.u) or 0, tonumber(d.t) or 0
	local held = decor.hold
	if held then
		if held.at then held.at = { x = held.at.x + fx * a + rx * b, y = held.at.y + fy * a + ry * b, z = held.at.z + up } end
		decor.dz += up
		held.h = (held.h + turn) % 360
		return
	end
	local f = pieceById(decor.sel)
	if f then
		ask("move", { f = f.id, x = f.x + fx * a + rx * b, y = f.y + fy * a + ry * b, z = f.z + up, h = ((f.h or 0) + turn) % 360 })
	end
end)

RegisterNUICallback("mg_sel", function(d, cb)
	if decor and type(d) == "table" then decor.sel = d.f end
	cb({ ok = true })
end)

---------------------------------------------------------------------------
-- The shop's close-up: the piece stands in front of you and the camera goes round it
---------------------------------------------------------------------------

local look = nil -- {item, at, ang, dist, up}

local function lookCam(ms)
	if not look then return end
	local rh = math.rad(look.ang)
	local cx = look.at.x + math.sin(rh) * look.dist
	local cy = look.at.y - math.cos(rh) * look.dist
	pcall(camera.set, { x = cx, y = cy, z = look.at.z + look.up }, { x = look.at.x, y = look.at.y, z = look.at.z + 0.5 }, 45, ms or 0)
end

RegisterNUICallback("mg_look", function(d, cb)
	cb({ ok = true })
	if type(d) ~= "table" or type(d.i) ~= "string" or not MG then return end
	local here = myPos()
	local c = camera.get()
	if not here or not c then return end
	local f = dirOf(c.heading, 0)
	if not look then
		local at = { x = here.x + f.x * 2.2, y = here.y + f.y * 2.2, z = here.z - 0.95 }
		-- facing you
		look = { at = at, ang = (c.heading + 180) % 360, h = (c.heading + 180) % 360, dist = 3, up = 1.4 }
	end
	look.item = d.i
	pvLast = 0
	pvAt = nil
	preview(d.i, look.at, look.h)
	lookCam(600)
end)

RegisterNUICallback("mg_orbit", function(d, cb)
	cb({ ok = true })
	if not look or type(d) ~= "table" then return end
	look.ang = (look.ang + (tonumber(d.a) or 0)) % 360
	look.dist = math.clamp(look.dist + (tonumber(d.z) or 0), 1.2, 7)
	look.up = math.clamp(look.up + (tonumber(d.u) or 0), 0.2, 4)
	lookCam(0)
end)

RegisterNUICallback("mg_lookend", function(_, cb)
	cb({ ok = true })
	if not look then return end
	look = nil
	preview(nil)
	pcall(camera.clear, 400)
end)

---------------------------------------------------------------------------
-- Lamps
---------------------------------------------------------------------------

net.on("hk_housing:lights", function(list_) lit = type(list_) == "table" and list_ or {} end)

local function lightsTick()
	if type(light) ~= "table" or type(light.set) ~= "function" then return end
	local here = myPos()
	local want = {}
	if here then
		local n = 0
		for _, L in lit do
			if n >= 100 then break end
			if (L.x - here.x) ^ 2 + (L.y - here.y) ^ 2 < 80 * 80 then
				n += 1
				local id = "hkl" .. L.id
				want[id] = true
				pcall(light.set, id, { x = L.x, y = L.y, z = L.z, colour = L.c, range = L.r or 6, intensity = L.i or 3 })
			end
		end
	end
	for id in litOn do
		if not want[id] then pcall(light.clear, id) end
	end
	litOn = want
end

---------------------------------------------------------------------------
-- The interior cleaner: the game's own parts a house hides (world.parts / world.hide, dev build)
---------------------------------------------------------------------------

local CAN_HIDE = type(world) == "table" and type(world.hide) == "function" and type(world.unhide) == "function"
local CAN_SCAN = type(world) == "table" and type(world.parts) == "function"

net.on("hk_housing:hides", function(list_) hides = type(list_) == "table" and list_ or {} end)

local function hidesTick()
	if not CAN_HIDE then return end
	local here = myPos()
	local want, n = {}, 0
	if here then
		for _, h in hides do
			if (h.x - here.x) ^ 2 + (h.y - here.y) ^ 2 < 400 * 400 then
				for i, part in h.list or {} do
					if n >= 900 then break end
					n += 1
					local id = "hkc" .. h.id .. ":" .. i
					want[id] = true
					-- the same values again do nothing, so asking each second keeps them after a reload
					pcall(world.hide, id, { model = part.m, x = part.x, y = part.y, z = part.z, radius = part.r or 0.4 })
				end
			end
		end
	end
	for id in hidOn do
		if not want[id] then pcall(world.unhide, id) end
	end
	hidOn = want
end

-- The page asks what of the game's own is in the house: grouped by model, each place listed.
RegisterNUICallback("mg_scan", function(_, cb)
	if not CAN_SCAN or not CAN_HIDE then
		cb({ ok = false, why = "world.parts / world.hide missing" })
		return
	end
	if not MG then cb({ ok = false, why = "no house" }) return end
	local z = MG.zone
	local at, r
	if type(z) == "table" and type(z.points) == "table" and #z.points >= 3 then
		local cx, cy = 0, 0
		for _, q in z.points do cx += q.x; cy += q.y end
		cx /= #z.points; cy /= #z.points
		r = 0
		for _, q in z.points do r = math.max(r, math.sqrt((q.x - cx) ^ 2 + (q.y - cy) ^ 2)) end
		at, r = { x = cx, y = cy, z = ((z.zmin or 0) + (z.zmax or 0)) / 2 }, math.min(50, r + 1)
	else
		local a = MG.anchor or myPos()
		at, r = { x = a.x, y = a.y, z = a.z }, 15
	end
	local ok, parts = pcall(world.parts, r, at)
	if not ok or type(parts) ~= "table" then cb({ ok = false, why = tostring(parts) }) return end
	-- our own furniture isn't the game's
	local mine = {}
	for _, f in MG.placed do table.insert(mine, f) end
	local by = {}
	for _, p in parts do
		if type(p.x) == "number" and (not z or not z.points or inside(z, p.x, p.y, p.z)) then
			local ours = false
			for _, f in mine do
				if (f.x - p.x) ^ 2 + (f.y - p.y) ^ 2 + (f.z - p.z) ^ 2 < 0.09 then ours = true break end
			end
			if not ours then
				by[p.model] = by[p.model] or { m = p.model, kind = p.kind, at = {} }
				if #by[p.model].at < 40 then table.insert(by[p.model].at, { x = p.x, y = p.y, z = p.z }) end
			end
		end
	end
	local out = {}
	for _, g in by do table.insert(out, g) end
	cb({ ok = true, list = out, hidden = MG.hides or 0 })
end)

-- Point and remove: look at a piece of the game's in the house, G takes it out, R takes out every
-- one like it in the house, Z puts the last back, Backspace ends.
local pick = nil -- {on, hit, part, last}
local pickNext = 0

local function nearestPart(at)
	local ok, parts = pcall(world.parts, 1.5, at)
	if not ok or type(parts) ~= "table" then return nil end
	local best, bd = nil, 1e9
	for _, p in parts do
		if type(p.x) == "number" then
			local d = (p.x - at.x) ^ 2 + (p.y - at.y) ^ 2 + (p.z - at.z) ^ 2
			-- walls and floors are big parts whose middle is far: a small thing near the spot wins
			if d < bd then best, bd = p, d end
		end
	end
	return best
end

-- The view's line through a spot on the screen (x, y from -1 to 1, y up; a = the page's width / height).
local function screenDir(c, sx, sy, a)
	local fwd = dirOf(c.heading, c.pitch)
	local rh = math.rad(c.heading)
	local right = { x = math.cos(rh), y = math.sin(rh), z = 0 }
	local up = { x = right.y * fwd.z - right.z * fwd.y, y = right.z * fwd.x - right.x * fwd.z, z = right.x * fwd.y - right.y * fwd.x }
	local t = math.tan(math.rad(c.fov or 50) / 2)
	local d = { x = fwd.x + right.x * sx * t * a + up.x * sy * t, y = fwd.y + right.y * sx * t * a + up.y * sy * t, z = fwd.z + right.z * sx * t * a + up.z * sy * t }
	local l = math.sqrt(d.x * d.x + d.y * d.y + d.z * d.z)
	return { x = d.x / l, y = d.y / l, z = d.z / l }
end

local pickKey -- a key the page handed over while the cursor is up
local function pickPressed(k)
	if pickKey == k then return true end
	return not focused and has(k) and input.pressed(k)
end

local function pickTick()
	local c = camera.get()
	if not c then return end
	if not focused and input.overlay_busy() then return end
	local dir = pick.screen and screenDir(c, pick.screen.x, pick.screen.y, pick.screen.a) or dirOf(c.heading, c.pitch)
	local t = now()
	if t >= pickNext then
		pickNext = t + 0.15
		local hit = { x = c.x + dir.x * 2.5, y = c.y + dir.y * 2.5, z = c.z + dir.z * 2.5 }
		if type(world.raycast) == "function" then
			local ok, h = pcall(world.raycast, { x = c.x, y = c.y, z = c.z }, { x = c.x + dir.x * 12, y = c.y + dir.y * 12, z = c.z + dir.z * 12 })
			if ok and type(h) == "table" then hit = { x = h.x, y = h.y, z = h.z } end
		end
		pick.part = hit and nearestPart(hit) or nil
		local p = pick.part
		if p then
			pcall(marker.set, "hkpick", { x = p.x, y = p.y, z = p.z, colour = "red", scale = 0.35, alpha = 0.85 })
		else
			pcall(marker.clear, "hkpick")
		end
		local data = { mode = "pick", model = p and p.model or nil, n = MG and MG.hides or 0, cursor = focused }
		local key = json.encode(data)
		if key ~= lastHud then lastHud = key; send("mg_hud", data) end
	end
	local p = pick.part
	if (pickPressed("g") or pickPressed("click")) and p then
		ask("hideadd", { { m = p.model, x = p.x, y = p.y, z = p.z, r = 0.4 } })
		pick.part = nil
	end
	if pickPressed("r") and p and MG then
		-- every piece of this model inside the footprint
		local z = MG.zone
		local cc, r = (function()
			if type(z) == "table" and type(z.points) == "table" and #z.points >= 3 then
				local cx, cy = 0, 0
				for _, q in z.points do cx += q.x; cy += q.y end
				cx /= #z.points; cy /= #z.points
				local rr = 0
				for _, q in z.points do rr = math.max(rr, math.sqrt((q.x - cx) ^ 2 + (q.y - cy) ^ 2)) end
				return { x = cx, y = cy, z = ((z.zmin or p.z) + (z.zmax or p.z)) / 2 }, math.min(50, rr + 1)
			end
			return { x = p.x, y = p.y, z = p.z }, 15
		end)()
		local ok, parts = pcall(world.parts, r, cc)
		local list = {}
		if ok and type(parts) == "table" then
			for _, q in parts do
				if q.model == p.model and type(q.x) == "number" and (not z or not z.points or inside(z, q.x, q.y, q.z)) then
					table.insert(list, { m = q.model, x = q.x, y = q.y, z = q.z, r = 0.4 })
				end
			end
		end
		if #list > 0 then ask("hideadd", list) end
	end
	if pickPressed("z") then ask("unhide", { last = true }) end
	if pickPressed("tab") then
		-- cursor up (click things on screen) or down (look around, the middle of the view)
		local on = not focused
		pick.screen = nil
		focus(on)
		send("mg_pickcursor", on)
	end
	local done = pickPressed("backspace") or pickPressed("h")
	pickKey = nil
	if done then
		pick = nil
		pcall(marker.clear, "hkpick")
		send("mg_pick", false)
		if MG then focus(true); send("mg_open", MG) end
	end
end

RegisterNUICallback("mg_pickaim", function(d, cb)
	cb({ ok = true })
	if pick and type(d) == "table" and tonumber(d.x) and tonumber(d.y) then
		pick.screen = { x = tonumber(d.x), y = tonumber(d.y), a = tonumber(d.a) or 16 / 9 }
		pickNext = 0
	end
end)

RegisterNUICallback("mg_pickkey", function(d, cb)
	cb({ ok = true })
	if pick and type(d) == "table" and type(d.k) == "string" then pickKey = d.k end
end)

RegisterNUICallback("mg_pick", function(_, cb)
	cb({ ok = CAN_SCAN and CAN_HIDE })
	if not (CAN_SCAN and CAN_HIDE) or not MG then return end
	pick = { on = true }
	focus(false)
	send("mg_pick", true)
end)

-- Peek: hide one model here for a moment, to see what it is.
local peekIds = {}
RegisterNUICallback("mg_peek", function(d, cb)
	cb({ ok = true })
	if not CAN_HIDE then return end
	for _, id in peekIds do pcall(world.unhide, id) end
	peekIds = {}
	if type(d) == "table" and type(d.at) == "table" and type(d.m) == "string" then
		for i, p in d.at do
			if i > 40 then break end
			local id = "hkpeek" .. i
			if pcall(world.hide, id, { model = d.m, x = p.x, y = p.y, z = p.z, radius = 0.4 }) then table.insert(peekIds, id) end
		end
	end
end)

---------------------------------------------------------------------------
-- Maids: each game walks its own copy of her through the house
---------------------------------------------------------------------------

local MAID_MODEL = "359c45c3dc9c9e9c" -- a_f_x_aa_genpop_casual_mixed_mid_00 (Kerosene's list, MIT)
local lastPeds = ""

local function maidsTick()
	if type(peds) ~= "table" or type(peds.place) ~= "function" then return end
	local here = myPos()
	local list = {}
	local t = now()
	for pid, v in maids do
		local stops = v.path.stops
		local door = v.path.door
		if here and (door.x - here.x) ^ 2 + (door.y - here.y) ^ 2 < 140 * 140 and #list < 4 then
			local per = v.secs / (#stops + 1)
			local step = math.floor((t - v.started) / per) + 1
			local goal = stops[step] or door
			local model = (type(v.model) == "string" and v.model ~= "") and v.model or MAID_MODEL
			model = model:gsub("^0x", "")
			table.insert(list, { x = door.x, y = door.y, z = door.z, heading = 0, model = model,
				walk = { x = goal.x, y = goal.y, z = goal.z } })
		end
		if t - v.started > v.secs + 5 then maids[pid] = nil end
	end
	local key = json.encode(list)
	if key ~= lastPeds then
		local ok, res = pcall(peds.place, list)
		if ok and res ~= false then lastPeds = key end
	end
end

net.on("hk_housing:maid", function(pid, v)
	if type(pid) ~= "string" then return end
	if type(v) ~= "table" or type(v.path) ~= "table" then
		maids[pid] = nil
		return
	end
	v.started = now()
	maids[pid] = v
end)

---------------------------------------------------------------------------
-- Dev tests (server console `hktest ...`): what the cleaner and the resident stop see
---------------------------------------------------------------------------

local function zoneCircle(z, fallback)
	if type(z) == "table" and type(z.points) == "table" and #z.points >= 3 then
		local cx, cy = 0, 0
		for _, q in z.points do cx += q.x; cy += q.y end
		cx /= #z.points; cy /= #z.points
		local r = 0
		for _, q in z.points do r = math.max(r, math.sqrt((q.x - cx) ^ 2 + (q.y - cy) ^ 2)) end
		return { x = cx, y = cy, z = ((z.zmin or 0) + (z.zmax or 0)) / 2 }, math.min(50, r + 1)
	end
	return fallback, 15
end

local testHides = {}
net.on("hk_housing:test", function(cmd, pid, arg, zone, anchor)
	local lines = {}
	local function say(s) table.insert(lines, s) end
	if type(zone) ~= "table" then zone = nil end
	local c, r = zoneCircle(zone, type(anchor) == "table" and anchor or myPos())
	if cmd == "scan" or cmd == "hide" then
		if not (CAN_SCAN and CAN_HIDE) then say("world.parts/world.hide missing") end
		local ok, parts = pcall(world.parts, r, c)
		if not ok or type(parts) ~= "table" then say("world.parts failed: " .. tostring(parts))
		else
			local by, n, inZone = {}, 0, 0
			for _, p in parts do
				n += 1
				if type(p.x) == "number" and (not zone or inside(zone, p.x, p.y, p.z)) then
					inZone += 1
					by[p.model] = by[p.model] or { n = 0, kind = p.kind, at = {} }
					by[p.model].n += 1
					table.insert(by[p.model].at, p)
				end
			end
			local kinds = 0
			for _ in by do kinds += 1 end
			say(`{n} parts in a {math.floor(r)} m sphere, {inZone} inside the footprint, {kinds} models`)
			local list = {}
			for m, g in by do table.insert(list, { m = m, g = g }) end
			table.sort(list, function(a, b) return a.g.n > b.g.n end)
			for i, e in list do
				if i > 25 then break end
				say(`{e.m} x{e.g.n} kind {e.g.kind}`)
			end
			if cmd == "hide" and arg then
				local count = 0
				for _, e in list do
					if arg == "all" or e.m == arg or (arg:sub(1, 4) == "kind" and tostring(e.g.kind) == arg:sub(5)) then
						for _, p in e.g.at do
							count += 1
							local id = "hkt" .. count
							table.insert(testHides, id)
							pcall(world.hide, id, { model = e.m, x = p.x, y = p.y, z = p.z, radius = 0.4 })
						end
					end
				end
				say(`hid {count} parts ({arg}) in this game only`)
			end
		end
	elseif cmd == "cleanroom" then
		-- what an owner does with the cleaner: every small object in the footprint, lamps and lights kept,
		-- saved with the house (the server checks and every game near hides them)
		local names = {}
		pcall(function() names = json.decode(files.read("html/partnames.json")) or {} end)
		local ok, parts = pcall(world.parts, r, c)
		local list, kept = {}, 0
		if ok and type(parts) == "table" then
			for _, p in parts do
				if p.kind == 15 and type(p.x) == "number" and (not zone or inside(zone, p.x, p.y, p.z)) then
					local n = string.lower(tostring(names[p.model] or ""))
					if n:find("lamp") or n:find("light") or n:find("candle") or n:find("fan") then kept += 1
					elseif #list < 900 then table.insert(list, { m = p.model, x = p.x, y = p.y, z = p.z, r = 0.4 }) end
				end
			end
		end
		net.emit("hk_housing:mgdo", "hideadd", pid, list)
		say(`asked the server to remove {#list} pieces ({kept} lamps and lights kept)`)
	elseif cmd == "hidestate" then
		local n, on = 0, 0
		for _, h in hides do n += #(h.list or {}) end
		for _ in hidOn do on += 1 end
		local here = myPos()
		say(`CAN_HIDE {tostring(CAN_HIDE)}; houses {#hides}; pieces {n}; kept up {on}; me {here and math.floor(here.x) .. "," .. math.floor(here.y) or "?"}`)
		for _, h in hides do say(`house {h.id} at {math.floor(h.x)},{math.floor(h.y)}; first {h.list and h.list[1] and h.list[1].m or "-"}`) end
	elseif cmd == "restore" then
		for _, id in testHides do pcall(world.unhide, id) end
		say(`brought back {#testHides} test hides`)
		testHides = {}
	elseif cmd == "peds" then
		if type(peds.hide_area) == "function" then
			local ok, n = pcall(peds.hide_area, r, c)
			say(`hide_area over the footprint ({math.floor(r)} m): {tostring(n)} of the game's people there (now hidden)`)
		else
			say("no peds.hide_area in this build")
		end
	end
	net.emit("hk_housing:testres", cmd, table.concat(lines, "\n"))
end)

---------------------------------------------------------------------------

local nextSlow = 0
on("tick", function()
	if decor then pcall(decorTick) end
	if pick then pcall(pickTick) end
	local t = now()
	if t >= nextSlow then
		nextSlow = t + 1
		pcall(lightsTick)
		pcall(hidesTick)
		pcall(maidsTick)
	end
end)

on("resource_stopping", function()
	clearMarks()
	if look then pcall(camera.clear, 0) end
	if focused then focus(false) end
end)

---------------------------------------------------------------------------
-- Furniture placed by this game (world.place, FasterMP 2026-12-21+): the server sends the pieces of
-- the houses near us, only what changed is taken down and put up again. Without world.place the
-- server shows the furniture itself (prop.place).
---------------------------------------------------------------------------

local CAN_PLACE = type(world) == "table" and type(world.place) == "function" and type(world.remove) == "function"
local furn = {} -- prop id -> furniture id -> {id, s}

local function tellCanPlace() net.emit("hk_housing:canplace", CAN_PLACE) end
tellCanPlace()
set_interval(30000, tellCanPlace)

local function sig(f)
	return `{f.m}|{f.x}|{f.y}|{f.z}|{f.rx or 0}|{f.ry or 0}|{f.h or 0}`
end

net.on("hk_housing:furn", function(hid, data)
	if not CAN_PLACE or type(hid) ~= "string" then return end
	local had = furn[hid] or {}
	local keep, add = {}, {}
	local items = type(data) == "table" and type(data.items) == "table" and data.items or {}
	for fid, f in items do
		local o = had[fid]
		local s = type(f) == "table" and type(f.m) == "string" and sig(f) or nil
		if s and o and o.s == s then
			keep[fid] = o
			had[fid] = nil
		elseif s then
			add[fid] = f
		end
	end
	-- the old ones first: a piece moved under 2 m wouldn't show beside its old self
	for _, o in had do pcall(world.remove, o.id) end
	for fid, f in add do
		local ok, id = pcall(world.place, { model = f.m, x = f.x, y = f.y, z = f.z, rx = f.rx or 0, ry = f.ry or 0, rz = f.h or 0,
			solid = true, frozen = true, distance = tonumber(data.d) or 80 })
		if ok and id then keep[fid] = { id = id, s = sig(f) } end
	end
	furn[hid] = next(keep) and keep or nil
end)

net.on("hk_housing:furnreset", function()
	if not CAN_PLACE then return end
	for _, h in furn do
		for _, o in h do pcall(world.remove, o.id) end
	end
	furn = {}
end)
