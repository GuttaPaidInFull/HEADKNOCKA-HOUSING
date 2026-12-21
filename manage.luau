-- HEADKNOCKA-HOUSING (c) 2026 HEADKNOCKA Scripts (Gutta). Licensed under the HEADKNOCKA Scripts License: see LICENSE. Not to be shared or re-released.
-- HEADKNOCKA-HOUSING (server): Manage property. Furniture (bought, kept in the house's furniture
-- storage, placed with Decorate as the server's own props), lamps, spots, rename, maids and the
-- interior cleaner (the game's own clutter hidden in a house). server.luau hands over what it
-- shares through the global HK; furniture.luau is the catalog.

if type(HK) ~= "table" then
	print("[HEADKNOCKA-HOUSING] manage.luau: server.luau didn't share HK; Manage property is off.")
	return
end

local props = HK.props
-- a light on its own (on a game fixture, a ceiling): no model, only the light
Furniture.items["_light"] = { p = 0, n = "Light switch", r = "lighting", l = "warm" }

-- colours a lamp can take (Alt → Colour), and brightness steps
local COLOURS = {
	{ "warm", "Warm white", { 255, 206, 150 } }, { "white", "Daylight", { 255, 255, 245 } }, { "cool", "Cool blue", { 170, 205, 255 } },
	{ "red", "Red", { 255, 50, 50 } }, { "pink", "Pink", { 255, 80, 180 } }, { "purple", "Purple", { 160, 90, 255 } },
	{ "blue", "Blue", { 50, 110, 255 } }, { "cyan", "Cyan", { 54, 214, 255 } }, { "green", "Green", { 70, 255, 140 } },
	{ "orange", "Orange", { 255, 140, 40 } },
}
local BRIGHT = { { 1, "Dim", 0.5 }, { 2, "Normal", 1 }, { 3, "Bright", 1.8 } }
local function colourOf(name)
	for _, c in COLOURS do if c[1] == name then return c end end
	return nil
end
local CAN_PROP = type(prop) == "table" and type(prop.place) == "function"
if not CAN_PROP then print("[HEADKNOCKA-HOUSING] this FasterMP has no prop.place: furniture can't be shown.") end

local function cfg(k, d)
	local v = Config[k]
	if v == nil then return d end
	return v
end

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------

local function anchor(p)
	return p.storage_at or p.doors[1]
end

local function count(t)
	local n = 0
	for _ in t or {} do n += 1 end
	return n
end

local function sourcesNear(p, r)
	local a = anchor(p)
	local out = {}
	if not a then return out end
	for _, pl in XEL.getPlayers() do
		local ok, pos = pcall(function() return pl:position() end)
		if ok and pos and (pos.x - a.x) ^ 2 + (pos.y - a.y) ^ 2 < r * r then table.insert(out, pl.source) end
	end
	return out
end

-- Is this spot in the house: inside its footprint (with some room for walls), else near it.
local function inHouse(p, x, y, z)
	local zone = p.zone
	if type(zone) == "table" and type(zone.points) == "table" and #zone.points >= 3 then
		if HK.insideZone({ points = zone.points, zmin = (zone.zmin or z) - 1.5, zmax = (zone.zmax or z) + 1.5 }, x, y, z) then return true end
		-- a little outside the line (a porch, a piece against the outer wall)
		for _, q in zone.points do
			if (q.x - x) ^ 2 + (q.y - y) ^ 2 < 4 then return true end
		end
		return false
	end
	local a = anchor(p)
	return a ~= nil and (a.x - x) ^ 2 + (a.y - y) ^ 2 < cfg("FurnitureRadius", 25) ^ 2 and math.abs(a.z - z) < 12
end

local function canDecorate(player, p)
	return HK.isOwner(player, p) or (p.keyDecor == true and HK.hasAccess(player, p))
end

local function item(id)
	return type(id) == "string" and Furniture.items[id] or nil
end

local function placed(p)
	p.furn = p.furn or {}
	return p.furn
end

local function stock(p)
	p.fstore = p.fstore or {}
	return p.fstore
end

local function furnValue(p)
	local v = 0
	for _, f in placed(p) do
		local it = item(f.i)
		if it then v += it.p end
	end
	for id, n in stock(p) do
		local it = item(id)
		if it then v += it.p * n end
	end
	return v
end

---------------------------------------------------------------------------
-- The props: furniture of houses with a player nearby is placed, the rest taken down
---------------------------------------------------------------------------

local live = {} -- prop id .. "/" .. furniture id -> server prop id, or true when the players' games place it
local liveCount = 0
local MAX_LIVE = 470 -- prop.place allows 512 per resource (the rest: previews)

-- Two ways to show furniture. "server": prop.place, 512 per resource for the whole city. "client":
-- each player's own game places the furniture of the houses near it (world.place, FasterMP 2026-12-21+),
-- so the city-wide limit is gone. Config.FurnitureMode "auto" picks client when every game online has it.
local CLIENT = false
local canPlace = {} -- source -> whether its game has world.place
local dirty = {} -- prop id -> its list changed since the players' games got it

local function key(p, fid) return p.id .. "/" .. fid end

local kicked = false
local streamTick
local function kick()
	if kicked or not CLIENT then return end
	kicked = true
	set_timeout(80, function() kicked = false; pcall(streamTick) end)
end

local function down(p, fid)
	local k = key(p, fid)
	local id = live[k]
	if id == true then
		live[k] = nil
		dirty[p.id] = true
		kick()
	elseif id then
		pcall(prop.remove, id)
		live[k] = nil
		liveCount -= 1
	end
end

local function up(p, fid, f)
	if CLIENT then
		down(p, fid)
		local it = item(f.i)
		if not it or not it.m then return false end
		live[key(p, fid)] = true
		dirty[p.id] = true
		kick()
		return true
	end
	if not CAN_PROP then return true end
	down(p, fid)
	if liveCount >= MAX_LIVE then return true end -- waits: the stream tick tells them
	local it = item(f.i)
	if not it or not it.m then return false end
	local ok, id = pcall(prop.place, { model = it.m, x = f.x, y = f.y, z = f.z, rx = f.rx or 0, ry = f.ry or 0, rz = f.h or 0,
		solid = true, frozen = true, distance = cfg("FurnitureDistance", 80) })
	if ok and type(id) == "number" then
		live[key(p, fid)] = id
		liveCount += 1
		return true
	end
	print("[HEADKNOCKA-HOUSING] furniture " .. tostring(f.i) .. " in " .. tostring(p.name) .. ": " .. tostring(id))
	return false
end

local shown = {} -- prop id -> true while its furniture is up
local bad = {} -- live keys the platform refused (a model it doesn't know): not tried again
local pausedTold = {} -- prop id -> os.time() the people there were last told the limit was hit
local sentTo = {} -- source -> {prop id -> true}: whose furniture that player's game has

net.limit("hk_housing:canplace", 10, 10000)
net.on("hk_housing:canplace", function(src, ok) canPlace[src] = ok == true end)

local function wantClient()
	local m = cfg("FurnitureMode", "auto")
	if m == "server" then return false end
	if m == "client" then return true end
	local any = false
	for _, pl in XEL.getPlayers() do
		any = true
		if canPlace[pl.source] ~= true then return false end
	end
	return any or CLIENT -- nobody on: stay as we are
end

-- What a player's game is sent for one house: the pieces up, by furniture id.
local function listOf(p)
	local items = {}
	for fid, f in placed(p) do
		if live[key(p, fid)] then
			local it = item(f.i)
			if it and it.m then items[fid] = { m = it.m, x = f.x, y = f.y, z = f.z, rx = f.rx, ry = f.ry, h = f.h } end
		end
	end
	return { d = cfg("FurnitureDistance", 80), items = items }
end

local function clientSync(r)
	local cache = {}
	local present = {}
	for _, pl in XEL.getPlayers() do
		local src = pl.source
		present[src] = true
		local have = sentTo[src] or {}
		sentTo[src] = have
		local ok, pos = pcall(function() return pl:position() end)
		for _, p in props do
			local a = anchor(p)
			local inRange = false
			if ok and pos and a and shown[p.id] then
				local reach = have[p.id] and r + 15 or r
				inRange = (pos.x - a.x) ^ 2 + (pos.y - a.y) ^ 2 < reach * reach
			end
			if inRange and (not have[p.id] or dirty[p.id]) then
				cache[p.id] = cache[p.id] or listOf(p)
				net.emit(src, "hk_housing:furn", p.id, cache[p.id])
				have[p.id] = true
			elseif not inRange and have[p.id] then
				net.emit(src, "hk_housing:furn", p.id, nil)
				have[p.id] = nil
			end
		end
	end
	for src in sentTo do
		if not present[src] then sentTo[src] = nil end
	end
	dirty = {}
end

-- Furniture is indoors: a house's pieces are up only while someone is in it or at its door
-- (Config.FurnitureStream metres from its storage spot or first door). In server mode only lived-in
-- houses count against the 512 placed objects; empty houses go down first, and if the limit is still
-- hit the people in the house are told instead of pieces going missing.
streamTick = function()
	local r = cfg("FurnitureStream", 45)
	local mode = wantClient()
	if mode ~= CLIENT then
		for _, id in live do
			if type(id) == "number" then pcall(prop.remove, id) end
		end
		live, liveCount, shown, bad, dirty, sentTo = {}, 0, {}, {}, {}, {}
		net.emit(-1, "hk_housing:furnreset")
		CLIENT = mode
		print(`[HEADKNOCKA-HOUSING] furniture: {mode and "each player's game places it (world.place)" or "server props (prop.place)"}`)
	end
	local want = {}
	for _, p in props do
		if p.owner ~= nil and next(placed(p)) ~= nil and #sourcesNear(p, r) > 0 then want[p.id] = true end
	end
	for _, p in props do
		if shown[p.id] and not want[p.id] then
			local head = p.id .. "/"
			for k, id in live do
				if k:sub(1, #head) == head then
					if type(id) == "number" then pcall(prop.remove, id); liveCount -= 1 end
					live[k] = nil
				end
			end
			shown[p.id] = nil
			dirty[p.id] = true
		end
	end
	local budget = CLIENT and 2000 or 40
	for _, p in props do
		if want[p.id] then
			shown[p.id] = true
			local missing = 0
			for fid, f in placed(p) do
				local k = key(p, fid)
				if not live[k] and not bad[k] then
					if not CLIENT and liveCount >= MAX_LIVE then
						missing += 1
					elseif budget > 0 then
						budget -= 1
						if not up(p, fid, f) then bad[k] = true end
					end
				end
			end
			if missing > 0 and os.time() - (pausedTold[p.id] or 0) > 300 then
				pausedTold[p.id] = os.time()
				print(`[HEADKNOCKA-HOUSING] furniture limit: {missing} pieces of {p.name} wait, {liveCount} up across the city`)
				for _, src in sourcesNear(p, r) do
					local pl = XEL.getPlayer(src)
					if pl then pcall(function() pl:notify(`{missing} pieces of furniture here are waiting: too many homes are furnished and lived in right now. They show as soon as there's room.`, "inform") end) end
				end
			end
		end
	end
	if CLIENT then clientSync(r) end
end
set_interval(2000, function() pcall(streamTick) end)

---------------------------------------------------------------------------
-- Lamps: lit ones go to every game, each draws the ones near it (client manage)
---------------------------------------------------------------------------

local function litList()
	local out = {}
	for _, p in props do
		if p.owner then
			for fid, f in placed(p) do
				local it = item(f.i)
				if it and it.l and f.on ~= false then
					local L = Furniture.lights[it.l] or Furniture.lights.warm
					local c = f.col and colourOf(f.col)
					local b = BRIGHT[f.bri or 2] or BRIGHT[2]
					local zUp = f.i == "_light" and 0 or (it.r == "lighting" and 0.6 or 0.4)
					table.insert(out, { id = p.id .. fid, x = f.x, y = f.y, z = f.z + zUp,
						c = c and c[3] or { L[1], L[2], L[3] }, r = (L.range or 6) * (f.bri == 3 and 1.4 or 1), i = math.min(20, (L.intensity or 3) * b[3]) })
				end
			end
		end
	end
	return out
end

local function sendLights(to)
	net.emit(to or -1, "hk_housing:lights", litList())
end

---------------------------------------------------------------------------
-- The interior cleaner: the game's own parts hidden in a house (client draws them; needs the
-- dev build's world.parts / world.hide)
---------------------------------------------------------------------------

local function hideList()
	local out = {}
	for _, p in props do
		if p.owner and type(p.hide) == "table" and #p.hide > 0 then
			local a = anchor(p)
			table.insert(out, { id = p.id, x = a and a.x or 0, y = a and a.y or 0, z = a and a.z or 0, list = p.hide })
		end
	end
	return out
end

local function sendHides(to)
	net.emit(to or -1, "hk_housing:hides", hideList())
end

---------------------------------------------------------------------------
-- What the Manage property page shows
---------------------------------------------------------------------------

local MAID_NAMES = { "Rosa", "Maria", "Lucia", "Carmen", "Daniela", "Gloria", "Yesenia", "Marisol" }

local function cleanNow(p)
	local last = p.cleanAt or p.boughtAt or os.time()
	local days = (os.time() - last) / 86400
	return math.max(0, math.floor((p.cleanPct or 100) - days * cfg("DirtPerDay", 12)))
end

local function manageData(player, p)
	local list = {}
	for fid, f in placed(p) do
		local it = item(f.i)
		table.insert(list, { id = fid, i = f.i, n = it and it.n or f.i, x = f.x, y = f.y, z = f.z, h = f.h or 0, on = f.on ~= false, l = it and it.l ~= nil,
			col = f.col, bri = f.bri or 2, sw = f.i == "_light" })
	end
	table.sort(list, function(a, b) return a.n < b.n end)
	local store = {}
	for id, n in stock(p) do
		local it = item(id)
		if it and n > 0 then table.insert(store, { i = id, n = it.n, c = n, p = it.p }) end
	end
	table.sort(store, function(a, b) return a.n < b.n end)
	local doors, locked = #p.doors, 0
	for _, d in p.doors do if d.locked ~= false then locked += 1 end end
	local maid = p.maid or {}
	return {
		id = p.id, name = p.nick or p.name, real = p.name, area = p.area, kind = p.kind,
		owner = HK.isOwner(player, p), mode = p.mode,
		since = p.boughtAt and HK.when(p.boughtAt) or nil,
		doors = doors, locked = locked, keys = count(p.keys), keyDecor = p.keyDecor == true,
		storage = p.storage, storageSpot = p.storage_at ~= nil, wardrobeSpot = p.wardrobe_at ~= nil, spawnSpot = p.spawn_at ~= nil,
		placed = list, stock = store, max = cfg("FurnitureMax", 60), value = furnValue(p),
		sellBack = math.floor((p.price or 0) * cfg("SellBack", 0.7)),
		clean = cleanNow(p), cleanAt = p.cleanAt and HK.when(p.cleanAt) or nil,
		maid = { plan = maid.plan, hour = maid.hour or 9, name = maid.name, next = maid.next and HK.when(maid.next) or nil, busy = maid.busy == true, coming = maid.comingAt and math.max(0, maid.comingAt - os.time()) or nil },
		prices = { once = cfg("MaidOnce", 350), daily = cfg("MaidDaily", 250), live = cfg("MaidLiveIn", 1400) },
		hides = type(p.hide) == "table" and #p.hide or 0,
		hidden = (function()
			local by, out = {}, {}
			for _, h in p.hide or {} do by[h.m] = (by[h.m] or 0) + 1 end
			for m, n in by do table.insert(out, { m = m, n = n }) end
			table.sort(out, function(a, b) return a.n > b.n end)
			return out
		end)(),
		zone = p.zone, anchor = anchor(p),
		bank = HK.money(player:getMoney("bank")),
	}
end

local function sendManage(player, p, open)
	net.emit(player.source, "hk_housing:mg", open and "open" or "data", manageData(player, p))
end

-- Everyone decorating or managing this house sees the change.
local watching = {} -- source -> prop id
local function refresh(p)
	for src, pid in watching do
		if pid == p.id then
			local pl = XEL.getPlayer(src)
			if pl and canDecorate(pl, p) then sendManage(pl, p, false) else watching[src] = nil end
		end
	end
end

function HK.openManage(player, p)
	if not canDecorate(player, p) then return player:notify("Only the owner can manage this place.", "error") end
	watching[player.source] = p.id
	sendManage(player, p, true)
end

---------------------------------------------------------------------------
-- Furniture
---------------------------------------------------------------------------

local function nextFid(p)
	p.fseq = (p.fseq or 0) + 1
	return "f" .. p.fseq
end

local function cleanPos(a)
	if type(a) ~= "table" then return nil end
	local x, y, z, h = tonumber(a.x), tonumber(a.y), tonumber(a.z), tonumber(a.h) or 0
	if not (x and y and z) or x ~= x or y ~= y or z ~= z or math.abs(x) > 100000 or math.abs(y) > 100000 or math.abs(z) > 5000 then return nil end
	h = h % 360
	local rx = math.clamp(tonumber(a.rx) or 0, -90, 90)
	local ry = math.clamp(tonumber(a.ry) or 0, -90, 90)
	return { x = math.floor(x * 1000 + 0.5) / 1000, y = math.floor(y * 1000 + 0.5) / 1000, z = math.floor(z * 1000 + 0.5) / 1000,
		h = math.floor(h * 10 + 0.5) / 10, rx = rx, ry = ry }
end

-- Two of one model closer than 2 m: the game shows only one of them. Say so instead of losing one.
local function tooClose(p, model, at, skip)
	for fid, f in placed(p) do
		if fid ~= skip then
			local it = item(f.i)
			if it and it.m == model and (f.x - at.x) ^ 2 + (f.y - at.y) ^ 2 + (f.z - at.z) ^ 2 < 4 then return true end
		end
	end
	return false
end

local function buy(player, p, id, qty)
	local it = item(id)
	qty = math.clamp(math.floor(tonumber(qty) or 1), 1, 10)
	if not it then return false end
	local have = count(placed(p))
	for _, n in stock(p) do have += n end
	if have + qty > cfg("FurnitureMax", 60) + cfg("FurnitureStock", 40) then
		player:notify("Your furniture storage is full. Place or sell some first.", "error")
		return false
	end
	local total = it.p * qty
	if not player:removeMoney("bank", total, "Furniture: " .. it.n) then
		player:notify("Not enough in the bank.", "error")
		return false
	end
	stock(p)[id] = (stock(p)[id] or 0) + qty
	HK.save()
	player:notify(`{qty > 1 and qty .. " × " or ""}{it.n} bought for {HK.money(total)}. It's in this house's furniture storage.`, "success")
	return true
end

local function place(player, p, id, at)
	local it = item(id)
	if not it then return end
	if (stock(p)[id] or 0) <= 0 then return player:notify("You don't have that in storage.", "error") end
	if count(placed(p)) >= cfg("FurnitureMax", 60) then return player:notify(`{cfg("FurnitureMax", 60)} pieces at most in one house.`, "error") end
	at = cleanPos(at)
	if not at or not inHouse(p, at.x, at.y, at.z) then return player:notify("That spot isn't in this house.", "error") end
	if tooClose(p, it.m, at) then return player:notify("Another one of these is within 2 m: the game shows only one. Move it a bit further.", "error") end
	stock(p)[id] -= 1
	if stock(p)[id] <= 0 then stock(p)[id] = nil end
	local fid = nextFid(p)
	placed(p)[fid] = { i = id, x = at.x, y = at.y, z = at.z, h = at.h, rx = at.rx, ry = at.ry, on = it.l and true or nil }
	HK.save()
	if shown[p.id] or #sourcesNear(p, cfg("FurnitureStream", 45)) > 0 then up(p, fid, placed(p)[fid]); shown[p.id] = true end
	if it.l then sendLights(); HK.eyeSync(p) end
	refresh(p)
	return fid
end

local function move(player, p, fid, at)
	local f = placed(p)[fid]
	if not f then return end
	local it = item(f.i)
	at = cleanPos(at)
	if not at or not it or not inHouse(p, at.x, at.y, at.z) then return player:notify("That spot isn't in this house.", "error") end
	if tooClose(p, it.m, at, fid) then return player:notify("Another one of these is within 2 m: the game shows only one.", "error") end
	f.x, f.y, f.z, f.h, f.rx, f.ry = at.x, at.y, at.z, at.h, at.rx, at.ry
	HK.save()
	up(p, fid, f)
	if it.l then sendLights(); HK.eyeSync(p) end
	refresh(p)
end

local function toStore(player, p, fid)
	local f = placed(p)[fid]
	if not f then return end
	down(p, fid)
	placed(p)[fid] = nil
	-- a light switch on its own just goes
	if f.i ~= "_light" then stock(p)[f.i] = (stock(p)[f.i] or 0) + 1 end
	HK.save()
	local it = item(f.i)
	if it and it.l then sendLights(); HK.eyeSync(p) end
	refresh(p)
end

local function sellPiece(player, p, fid, fromStock)
	local id
	if fromStock then
		id = fid
		if (stock(p)[id] or 0) <= 0 then return end
		stock(p)[id] -= 1
		if stock(p)[id] <= 0 then stock(p)[id] = nil end
	else
		local f = placed(p)[fid]
		if not f then return end
		id = f.i
		down(p, fid)
		placed(p)[fid] = nil
	end
	local it = item(id)
	local back = it and math.floor(it.p * cfg("FurnitureSellBack", 0.5)) or 0
	if back > 0 then player:addMoney("bank", back, "Sold furniture: " .. (it and it.n or id)) end
	HK.save()
	player:notify(`Sold {it and it.n or "it"} for {HK.money(back)}.`, "inform")
	if it and it.l then sendLights() end
	refresh(p)
end

local function duplicate(player, p, fid)
	local f = placed(p)[fid]
	if not f then return end
	if (stock(p)[f.i] or 0) <= 0 and not buy(player, p, f.i, 1) then return end
	local rh = math.rad(f.h or 0)
	-- 2.2 m to its right: far enough for the game to show both
	local at = { x = f.x + math.cos(rh) * 2.2, y = f.y + math.sin(rh) * 2.2, z = f.z, h = f.h, rx = f.rx, ry = f.ry }
	return place(player, p, f.i, at)
end

---------------------------------------------------------------------------
-- Maids
---------------------------------------------------------------------------

local LOCAL = function(t) return t + cfg("TimeOffsetHours", -5) * 3600 end

local function nextVisit(p, from)
	local m = p.maid
	if not m or not m.plan or m.plan == "once" then return nil end
	local hours = m.plan == "live" and cfg("MaidLiveInHours", { 7, 13, 18 }) or { m.hour or 9 }
	local t = from or os.time()
	local lt = LOCAL(t)
	local dayStart = lt - lt % 86400
	for add = 0, 2 do
		for _, h in hours do
			local at = dayStart + add * 86400 + h * 3600 - cfg("TimeOffsetHours", -5) * 3600
			if at > t + 60 then return at end
		end
	end
	return nil
end

-- Where she goes: in the front door, each furnished spot (up to 5), the storage, back out.
local function maidPath(p)
	local d = p.doors[1]
	if not d then return nil end
	local stops = {}
	local seen = 0
	for _, f in placed(p) do
		if seen >= cfg("MaidStops", 6) then break end
		seen += 1
		-- beside the piece, on its floor (a spot 1 m up left her floating, or on top of a table)
		local h = math.rad((f.h or 0) - 90)
		table.insert(stops, { x = f.x + math.cos(h) * 0.9, y = f.y + math.sin(h) * 0.9, z = f.z + 0.1 })
	end
	if p.storage_at then table.insert(stops, { x = p.storage_at.x, y = p.storage_at.y, z = p.storage_at.z }) end
	if #stops == 0 and type(p.zone) == "table" and type(p.zone.points) == "table" and #p.zone.points >= 3 then
		local cx, cy = 0, 0
		for _, q in p.zone.points do cx += q.x; cy += q.y end
		table.insert(stops, { x = cx / #p.zone.points, y = cy / #p.zone.points, z = d.z })
	end
	if #stops == 0 then table.insert(stops, { x = d.x, y = d.y, z = d.z }) end
	-- she walks up from the garage spot (the driveway), else from 10 m out in front of the door
	local start = p.garage and { x = p.garage.x, y = p.garage.y, z = p.garage.z }
	if not start then
		local h = math.rad((d.heading or 0) + 90)
		start = { x = d.x + math.cos(h) * 10, y = d.y + math.sin(h) * 10, z = d.z }
	end
	return { door = { x = d.x, y = d.y, z = d.z }, start = start, stops = stops }
end

local function finishVisit(p)
	local m = p.maid
	if not m then return end
	m.busy = nil
	if type(HK) == "table" and HK.maidDoors then pcall(HK.maidDoors, p, false) end
	p.cleanPct, p.cleanAt = 100, os.time()
	-- what was knocked about goes back where it belongs (the props are frozen; a re-place fixes any the game moved)
	if shown[p.id] then
		for fid, f in placed(p) do up(p, fid, f) end
	end
	if m.plan == "once" then p.maid = { name = m.name, hour = m.hour } else m.next = nextVisit(p) end
	HK.save()
	net.emit(-1, "hk_housing:maid", p.id, nil)
	local owner = XEL.getPlayerByCitizenId(p.owner)
	if owner then owner:notify(`{m.name or "The maid"} finished cleaning {p.nick or p.name}.`, "success", 7000) end
	refresh(p)
end

local function startVisit(p)
	local m = p.maid
	if not m or m.busy then return end
	local path = maidPath(p)
	if not path then
		print(`[HEADKNOCKA-HOUSING] maid for {p.id}: the house has no door, so she can't come in`)
		m.comingAt = nil
		return refresh(p)
	end
	-- the daily maid is paid when she comes (by an owner who's away, when they're back)
	if m.plan == "daily" or m.plan == "live" then
		local fee = m.plan == "daily" and cfg("MaidDaily", 250) or 0
		if fee > 0 then
			local owner = XEL.getPlayerByCitizenId(p.owner)
			if owner then
				if not owner:removeMoney("bank", fee, "Maid " .. (p.nick or p.name)) then
					owner:notify(`The maid couldn't be paid ({HK.money(fee)}): she stopped coming.`, "error", 8000)
					p.maid = { name = m.name, hour = m.hour }
					HK.save()
					return refresh(p)
				end
			else
				m.owed = (m.owed or 0) + fee
			end
		end
	end
	m.busy = true
	m.comingAt = nil
	m.name = m.name or MAID_NAMES[math.random(#MAID_NAMES)]
	-- each game adds the house's own furniture as spots (up to MaidStops in all), so the visit is sized for that
	local secs = cfg("MaidSecondsPerStop", 25) * (math.max(#path.stops, cfg("MaidStops", 6)) + 1) + cfg("MaidWalkUpSeconds", 15)
	-- the doors stand open while she's in: she walks round what's in the way, and a locked door is
	if type(HK) == "table" and HK.maidDoors then pcall(HK.maidDoors, p, true) end
	net.emit(-1, "hk_housing:maid", p.id, { name = m.name, path = path, secs = secs, walkUp = cfg("MaidWalkUpSeconds", 15), model = cfg("MaidModel", ""),
		zone = p.zone, stops = cfg("MaidStops", 6), scenarios = cfg("MaidScenarios", { "BAE80858" }) })
	print(`[HEADKNOCKA-HOUSING] maid {m.name} sent to {p.id}: {#path.stops} stops, {secs} s`)
	HK.save()
	refresh(p)
	set_timeout(secs * 1000 + 3000, function() pcall(finishVisit, p) end)
end

set_interval(30 * 1000, function()
	local t = os.time()
	for _, p in props do
		local m = p.maid
		if p.owner and m and m.plan and not m.busy and m.next and t >= m.next then
			pcall(startVisit, p)
		end
	end
end)

-- Owed maid money is paid when the owner is back; the live-in maid is paid by the week.
XEL.on("playerLoaded", function(player)
	set_timeout(4000, function()
		for _, p in props do
			if p.owner == player.citizenid and p.maid then
				local m = p.maid
				if (m.owed or 0) > 0 then
					if player:removeMoney("bank", m.owed, "Maid " .. (p.nick or p.name)) then m.owed = nil
					else
						player:notify("Your maid wasn't paid: she stopped coming.", "error", 8000)
						p.maid = { name = m.name, hour = m.hour }
					end
				end
				if m.plan == "live" and (m.paidUntil or 0) < os.time() then
					if player:removeMoney("bank", cfg("MaidLiveIn", 1400), "Live-in maid " .. (p.nick or p.name)) then m.paidUntil = os.time() + 7 * 86400
					else player:notify("Your live-in maid wasn't paid: she left.", "error", 8000); p.maid = { name = m.name, hour = m.hour } end
				end
			end
		end
		HK.save()
		local who = XEL.getPlayer(player.source)
		if who then
			net.emit(who.source, "hk_housing:lights", litList())
			net.emit(who.source, "hk_housing:hides", hideList())
		end
	end)
end)

local function hireMaid(player, p, plan, hour)
	hour = math.clamp(math.floor(tonumber(hour) or 9), 0, 23)
	local m = p.maid or {}
	if plan == "once" then
		if m.busy then return player:notify("She's cleaning right now.", "inform") end
		if not player:removeMoney("bank", cfg("MaidOnce", 350), "Maid " .. (p.nick or p.name)) then return player:notify("Not enough in the bank.", "error") end
		p.maid = { plan = m.plan or "once", hour = m.hour or hour, name = m.name, next = m.next, paidUntil = m.paidUntil }
		if p.maid.plan == "once" then p.maid.next = nil end
		player:notify("A maid is on her way.", "success")
		p.maid.comingAt = os.time() + cfg("MaidArriveSeconds", 20)
		set_timeout(cfg("MaidArriveSeconds", 20) * 1000, function()
			local ok, err = pcall(startVisit, p)
			if not ok then print(`[HEADKNOCKA-HOUSING] maid for {p.id} couldn't start: {err}`) end
		end)
	elseif plan == "daily" then
		p.maid = { plan = "daily", hour = hour, name = m.name }
		p.maid.next = nextVisit(p)
		player:notify(`A maid comes every day at {hour % 12 == 0 and 12 or hour % 12}:00 {hour < 12 and "AM" or "PM"}, {HK.money(cfg("MaidDaily", 250))} a visit.`, "success", 7000)
	elseif plan == "live" then
		if not player:removeMoney("bank", cfg("MaidLiveIn", 1400), "Live-in maid " .. (p.nick or p.name)) then return player:notify("Not enough in the bank.", "error") end
		p.maid = { plan = "live", hour = hour, name = m.name, paidUntil = os.time() + 7 * 86400 }
		p.maid.next = nextVisit(p)
		player:notify("A live-in maid moved in. She cleans three times a day.", "success", 7000)
	elseif plan == "cancel" then
		p.maid = { name = m.name, hour = m.hour }
		player:notify("No more maid visits.", "inform")
	end
	HK.save()
	refresh(p)
end

---------------------------------------------------------------------------
-- Requests from the page (client manage)
---------------------------------------------------------------------------

local function spotHere(player)
	local ok, pos = pcall(function() return player:position() end)
	return ok and pos or nil
end

-- Defined further down (previews and carried pieces), used by the handler below.
local previews, grabbed, clearPreview, letGo = {}, {}, nil, nil

net.limit("hk_housing:mgdo", 40, 5000)
net.on("hk_housing:mgdo", function(src, what, pid, a)
	local player = XEL.getPlayer(src)
	local p = type(pid) == "string" and props[pid] or nil
	if not player or not p or type(what) ~= "string" then return end
	XEL.thread(function()
		if what == "open" then return HK.openManage(player, p) end
		if what == "close" then watching[src] = nil; clearPreview(src); letGo(src) return end
		if not canDecorate(player, p) then return player:notify("Only the owner can do that.", "error") end
		local owner = HK.isOwner(player, p)
		if what == "buy" and type(a) == "table" then
			buy(player, p, a.i, a.q)
			refresh(p)
		elseif what == "place" and type(a) == "table" then
			clearPreview(src)
			place(player, p, a.i, a)
		elseif what == "move" and type(a) == "table" then
			clearPreview(src)
			if grabbed[src] and grabbed[src][2] == tostring(a.f) then grabbed[src] = nil end
			move(player, p, tostring(a.f), a)
			local f = placed(p)[tostring(a.f)]
			if f and not live[key(p, tostring(a.f))] then up(p, tostring(a.f), f) end
		elseif what == "store" then
			if grabbed[src] and grabbed[src][2] == tostring(a) then grabbed[src] = nil end
			clearPreview(src)
			toStore(player, p, tostring(a))
		elseif what == "grab" then
			-- carried in Decorate: the piece comes down, the preview shows it where you look
			local fid = tostring(a)
			if placed(p)[fid] then
				letGo(src)
				down(p, fid)
				grabbed[src] = { p.id, fid }
			end
		elseif what == "ungrab" then
			clearPreview(src)
			letGo(src)
		elseif what == "pvbuy" and type(a) == "table" then
			clearPreview(src)
			if buy(player, p, a.i, 1) then place(player, p, a.i, a) end
			refresh(p)
		elseif what == "sell" and owner then
			sellPiece(player, p, tostring(a), false)
		elseif what == "sellstock" and owner then
			sellPiece(player, p, tostring(a), true)
		elseif what == "dup" then
			duplicate(player, p, tostring(a))
		elseif what == "lampset" and type(a) == "table" then
			local f = placed(p)[tostring(a.f)]
			if f and item(f.i) and item(f.i).l then
				if a.col ~= nil and colourOf(a.col) then f.col = a.col end
				if a.bri ~= nil and BRIGHT[tonumber(a.bri) or 0] then f.bri = tonumber(a.bri) end
				f.on = true
				HK.save(); sendLights(); HK.eyeSync(p); refresh(p)
			end
		elseif what == "addlight" and type(a) == "table" then
			local n = 0
			for _, f in placed(p) do if f.i == "_light" then n += 1 end end
			if n >= cfg("LightSwitches", 12) then return player:notify(`{cfg("LightSwitches", 12)} light switches at most.`, "error") end
			local at = cleanPos(a)
			if not at or not inHouse(p, at.x, at.y, at.z) then return player:notify("Look at a spot inside the house.", "error") end
			local fid = nextFid(p)
			placed(p)[fid] = { i = "_light", x = at.x, y = at.y, z = at.z, h = 0, on = true }
			HK.save(); sendLights(); HK.eyeSync(p); refresh(p)
			player:notify("Light switch added. Hold Alt and look at it to switch it or change its colour.", "success", 6000)
		elseif what == "light" and type(a) == "table" then
			local changed = false
			for fid, f in placed(p) do
				local it = item(f.i)
				if it and it.l and (a.f == nil or a.f == fid) then
					local on = a.on == true
					if (f.on ~= false) ~= on then f.on = on; changed = true end
				end
			end
			if changed then HK.save(); sendLights(); HK.eyeSync(p); refresh(p) end
		elseif what == "rename" and owner then
			local text = type(a) == "string" and XEL.trim(a):gsub("[%c<>]", ""):sub(1, 32) or ""
			p.nick = text ~= "" and text ~= p.name and text or nil
			HK.save()
			HK.pushAll()
			HK.eyeSync(p)
			refresh(p)
		elseif what == "spot" and owner and (a == "storage" or a == "wardrobe" or a == "spawn") then
			local pos = spotHere(player)
			if not pos or not inHouse(p, pos.x, pos.y, pos.z) then return player:notify("Stand inside the house.", "error") end
			local spot = { x = pos.x, y = pos.y, z = pos.z }
			if a == "spawn" then
				local okh, h = pcall(function() return player:heading() end)
				spot.h = okh and tonumber(h) or nil
				p.spawn_at = spot
				HK.save()
				player:notify("You'll wake up here when you pick this house at the spawn screen.", "success")
				return refresh(p)
			end
			if a == "storage" then p.storage_at = spot else p.wardrobe_at = spot end
			HK.save()
			HK.eyeSync(p)
			player:notify(a == "storage" and "Storage moved here. Hold Alt here to open it." or "Wardrobe set here. Hold Alt here to change clothes.", "success")
			refresh(p)
		elseif what == "keydecor" and owner then
			p.keyDecor = a == true or nil
			HK.save()
			HK.eyeSync(p)
			refresh(p)
		elseif what == "lockall" then
			HK.setAll(player, p, a == true)
			HK.eyeSync(p)
			refresh(p)
		elseif what == "keys" and owner then
			HK.keysMenu(player, p)
			HK.eyeSync(p)
			refresh(p)
		elseif what == "sellhouse" and owner then
			watching[src] = nil
			HK.sell(player, p)
		elseif what == "maid" and owner and type(a) == "table" then
			hireMaid(player, p, a.plan, a.hour)
		elseif what == "maidhome" and owner then
			if p.maid and p.maid.busy then finishVisit(p) end
		elseif what == "maidtip" then
			if player:removeMoney("bank", 50, "Maid tip") then player:notify("You tipped her $50.", "inform") end
		elseif (what == "hideadd" or what == "unhide") and owner and type(a) == "table" then
			-- point and remove: one piece (or all like it) at a time; unhide brings pieces back
			p.hide = p.hide or {}
			if what == "hideadd" then
				local added = 0
				for _, h in a do
					if #p.hide >= cfg("CleanerMaxHides", 900) then break end
					if type(h) == "table" and type(h.m) == "string" and h.m:match("^0x%x+$") and #h.m == 18 then
						local x, y, z = tonumber(h.x), tonumber(h.y), tonumber(h.z)
						local dup = false
						for _, o in p.hide do
							if o.m == h.m:lower() and math.abs(o.x - (x or 0)) < 0.05 and math.abs(o.y - (y or 0)) < 0.05 and math.abs(o.z - (z or 0)) < 0.05 then dup = true break end
						end
						if not dup and x and y and z and inHouse(p, x, y, z) then
							table.insert(p.hide, { m = h.m:lower(), x = x, y = y, z = z, r = math.clamp(tonumber(h.r) or 0.4, 0.1, 3) })
							added += 1
						end
					end
				end
				p.hideLog = p.hideLog or {}
				if added > 0 then table.insert(p.hideLog, added) end
				if #p.hideLog > 50 then table.remove(p.hideLog, 1) end
			elseif a.last then
				local n = p.hideLog and table.remove(p.hideLog) or 1
				for _ = 1, n do table.remove(p.hide) end
			elseif type(a.m) == "string" then
				-- every piece of that model (a.m) back
				local keep = {}
				for _, h in p.hide do if h.m ~= a.m:lower() then table.insert(keep, h) end end
				p.hide = keep
				p.hideLog = nil
			end
			if #p.hide == 0 then p.hide, p.hideLog = nil, nil end
			HK.save()
			sendHides()
			refresh(p)
		elseif what == "hide" and owner and type(a) == "table" then
			-- a = list of {m, x, y, z, r}: the game's own parts this house hides (the cleaner)
			local list = {}
			for i, h in a do
				if i > cfg("CleanerMaxHides", 900) then break end
				if type(h) == "table" and type(h.m) == "string" and h.m:match("^0x%x+$") and #h.m == 18 then
					local x, y, z = tonumber(h.x), tonumber(h.y), tonumber(h.z)
					if x and y and z and inHouse(p, x, y, z) then
						table.insert(list, { m = h.m:lower(), x = x, y = y, z = z, r = math.clamp(tonumber(h.r) or 0.4, 0.1, 3) })
					end
				end
			end
			p.hide = #list > 0 and list or nil
			p.hideLog = nil
			HK.save()
			sendHides()
			player:notify(#list > 0 and `{#list} of the game's pieces cleared from this house.` or "The house is back as the game made it.", "success")
			refresh(p)
		end
	end)
end)

---------------------------------------------------------------------------
-- Previews: the real model where the player looks (Decorate, Try in room) or in front of
-- them (the shop's close-up). One per player, not solid; it goes when they stop.
---------------------------------------------------------------------------

-- previews: source -> prop id; grabbed: source -> {prop id, furniture id}, a placed piece taken
-- down while it is carried (both declared above the mgdo handler)

clearPreview = function(src)
	local id = previews[src]
	if id then
		pcall(prop.remove, id)
		previews[src] = nil
	end
end

letGo = function(src)
	local g = grabbed[src]
	grabbed[src] = nil
	local p = g and props[g[1]]
	local f = p and placed(p)[g[2]]
	if f and not live[key(p, g[2])] and shown[p.id] then up(p, g[2], f) end
end

net.limit("hk_housing:pv", 40, 5000)
net.on("hk_housing:pv", function(src, pid, a)
	local player = XEL.getPlayer(src)
	local p = type(pid) == "string" and props[pid] or nil
	if not player or not p or not CAN_PROP then return end
	if type(a) ~= "table" then return clearPreview(src) end
	if not canDecorate(player, p) then return end
	local it = item(a.i)
	local at = cleanPos(a)
	local an = anchor(p)
	if not it or not at or not an or (an.x - at.x) ^ 2 + (an.y - at.y) ^ 2 > 60 * 60 then return end
	clearPreview(src)
	local ok, id = pcall(prop.place, { model = it.m, x = at.x, y = at.y, z = at.z, rz = at.h, solid = false, frozen = true, distance = 60 })
	if ok and type(id) == "number" then previews[src] = id end
end)

XEL.on("playerUnloaded", function(_, _, source)
	canPlace[source], sentTo[source] = nil, nil
	clearPreview(source)
	letGo(source)
end)

---------------------------------------------------------------------------
-- Lamps on the third eye: server.luau's wanted() adds these for the owner and key holders
---------------------------------------------------------------------------

function HK.lampTargets(p)
	local out = {}
	if not p.owner then return out end
	for fid, f in placed(p) do
		local it = item(f.i)
		if it and it.l then
			local on = f.on ~= false
			out["l:" .. fid] = {
				title = (it.n or "Light") .. (on and " · on" or " · off"),
				zone = { x = f.x, y = f.y, z = f.z + (f.i == "_light" and 0 or 0.5), radius = f.i == "_light" and 0.6 or 0.5 },
				distance = f.i == "_light" and 5 or 3,
				options = {
					{ name = "lamp", label = on and "Turn off" or "Turn on", icon = "fas fa-lightbulb" },
					{ name = "lampcolour", label = "Colour", icon = "fas fa-palette" },
					{ name = "lampbright", label = "Brightness", icon = "fas fa-sun" },
				},
				data = { prop = p.id, lamp = fid },
			}
		end
	end
	return out
end

local function lampSet(player, p, fid, what)
	local f = placed(p)[fid]
	local it = f and item(f.i)
	if not f or not it or not it.l then return end
	if what == "lamp" then
		f.on = f.on == false
	elseif what == "lampcolour" then
		local items = {}
		for _, c in COLOURS do table.insert(items, { label = c[2], value = c[1], right = f.col == c[1] and "on" or nil }) end
		local pick = player:menu({ title = "Colour · " .. it.n, items = items })
		if not colourOf(pick) then return end
		f.col, f.on = pick, true
	elseif what == "lampbright" then
		local items = {}
		for _, b in BRIGHT do table.insert(items, { label = b[2], value = b[1], right = (f.bri or 2) == b[1] and "on" or nil }) end
		local pick = player:menu({ title = "Brightness · " .. it.n, items = items })
		if type(pick) ~= "number" or not BRIGHT[pick] then return end
		f.bri, f.on = pick, true
	end
	HK.save()
	sendLights()
	HK.eyeSync(p)
	refresh(p)
end

-- Alt at the door: Manage property; Alt at the wardrobe spot.
function HK.onEye(player, p, option, data)
	if (option == "lamp" or option == "lampcolour" or option == "lampbright") and type(data) == "table" then
		if not HK.hasAccess(player, p) then return player:notify("Locked.", "inform") end
		return lampSet(player, p, tostring(data.lamp), option)
	end
	if option == "manage" then
		HK.openManage(player, p)
	elseif option == "wardrobe" then
		if not HK.hasAccess(player, p) then return player:notify("Locked.", "inform") end
		local ok, why = call("xel_clothing", "staffWardrobe", player.source, true)
		if not ok then player:notify("The wardrobe can't open: " .. tostring(why), "error") end
	end
end

-- Sold, moved out or lost: furniture goes back for half to whoever sold (or nobody, when it was lost).
function HK.onRelease(p, player)
	local value = furnValue(p)
	for fid in placed(p) do down(p, fid) end
	shown[p.id] = nil
	if player and value > 0 then
		local back = math.floor(value * cfg("FurnitureSellBack", 0.5))
		player:addMoney("bank", back, "Furniture sold with " .. p.name)
	end
	p.furn, p.fstore, p.fseq, p.maid, p.hide, p.nick, p.keyDecor, p.wardrobe_at, p.spawn_at = nil, nil, nil, nil, nil, nil, nil, nil, nil
	p.cleanPct, p.cleanAt = nil, nil
	sendLights()
	sendHides()
end

-- A new owner: the house starts clean.
local was = {}
for id, p in props do was[id] = p.owner end
set_interval(3000, function()
	for id, p in props do
		if p.owner and was[id] ~= p.owner then
			p.boughtAt, p.cleanPct, p.cleanAt = os.time(), 100, os.time()
			HK.save()
		end
		was[id] = p.owner
	end
end)

-- Dev tests (devtest.luau): the same steps a player's page takes.
function HK.testPlace(player, p, id, at)
	return place(player, p, id, at)
end
function HK.testClear(p)
	local n = 0
	for fid in placed(p) do down(p, fid); n += 1 end
	p.furn, p.fstore = nil, nil
	HK.save()
	sendLights()
	HK.eyeSync(p)
	return n
end

-- /decorate: Manage property for the house you stand in.
register_command("decorate", function(src)
	local player = XEL.getPlayer(src)
	if not player then return end
	local pos = spotHere(player)
	if not pos then return end
	for _, p in props do
		if p.owner and canDecorate(player, p) and inHouse(p, pos.x, pos.y, pos.z) then
			watching[src] = p.id
			return net.emit(src, "hk_housing:mg", "decorate", manageData(player, p))
		end
	end
	player:notify("Stand in a place you own (or have a decorating key to).", "error")
end, { help = "Decorate the house you're standing in" })

XEL.on("playerUnloaded", function(_, _, source) watching[source] = nil end)

set_timeout(2500, function()
	sendLights()
	sendHides()
	for _, p in props do
		if p.maid and p.maid.busy then p.maid.busy = nil end
		if p.maid and p.maid.plan and p.maid.plan ~= "once" and not p.maid.next then p.maid.next = nextVisit(p) end
	end
end)

on("resource_stopping", function()
	previews = {}
	if CAN_PROP then pcall(prop.clear) end
end)

print("[HEADKNOCKA-HOUSING] Manage property: " .. count(Furniture.items) .. " pieces of furniture in the shop.")
