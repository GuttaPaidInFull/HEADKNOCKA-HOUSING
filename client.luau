-- HEADKNOCKA-HOUSING (c) 2026 HEADKNOCKA Scripts (Gutta). Licensed under the HEADKNOCKA Scripts License: see LICENSE. Not to be shared or re-released.
-- HEADKNOCKA-HOUSING (client): hands the player's places and cars to the phone (HEADKNOCKA-PHONES or Phone Lite), whose own
-- phone screen shows the Properties and Garage apps, and sets map waypoints.
-- (Until 1.1.1 this resource put its own tiles in the game's phone; HEADKNOCKA-PHONES 2.0 does now.)

-- The phone: HEADKNOCKA-PHONES, or the free HEADKNOCKA Phone Lite (headknocka-phone-lite), whichever runs.
local PHONE = "HEADKNOCKA-PHONES"
do
	local names = { "HEADKNOCKA-PHONES", "headknocka-phone-lite" }
	local function find()
		for _, name in names do
			local _, why = call(name, "__hk_phone_probe")
			if not (type(why) == "string" and why:find("is not running", 1, true)) then
				PHONE = name
				return
			end
		end
	end
	find()
	set_interval(5000, find)
end

local S = { mine = {}, sale = {}, rent = {}, bank = "-" }
local cars = nil

-- Map pins for the places you own (green) or hold keys to (blue).
local houseIcon = nil
if type(map) == "table" and type(map.icon) == "function" then
	local ok, h = pcall(map.icon, "house", "icons/house.png")
	if ok then houseIcon = h end
end
local function pins()
	if type(map) ~= "table" or type(map.marks) ~= "function" then return end
	local list = {}
	for _, p in S.mine do
		if type(p.at) == "table" and type(p.at.x) == "number" then
			local label = string.sub(tostring(p.name or "Home"), 1, 32)
			local m = { x = p.at.x, y = p.at.y, z = p.at.z or 0, kind = "place", label = label }
			if houseIcon then m.icon, m.colour = houseIcon, p.mine and "green" or "blue" end
			table.insert(list, m)
		end
	end
	pcall(map.marks, #list > 0 and list or nil)
end

-- The game's own residents leave a place once a player owns it: every 2 s, people of the game's
-- (not players) inside an owned place's footprint, or near its storage spot, are taken away.
local owned = {}
net.on("hk_housing:owned", function(list_) owned = type(list_) == "table" and list_ or {} end)



local function inside(zone, x, y, z)
	local pts = zone.points
	if type(pts) ~= "table" or #pts < 3 then return false end
	if zone.zmin and z < zone.zmin then return false end
	if zone.zmax and z > zone.zmax then return false end
	local hit, j = false, #pts
	for i = 1, #pts do
		local a, b = pts[i], pts[j]
		if ((a.y > y) ~= (b.y > y)) and (x < (b.x - a.x) * (y - a.y) / (b.y - a.y) + a.x) then hit = not hit end
		j = i
	end
	return hit
end

-- The game's own residents leave an owned place. Each game makes them itself, so this game takes them
-- away: peds.clear_area (FasterMP with it, from the BUILD-XELBRIDGE build) around each owned place near us,
-- every 2 s: a circle around its footprint, or ResidentRadius around its storage spot.
local function circleOf(spot)
	local z = spot.zone
	if type(z) == "table" and type(z.points) == "table" and #z.points >= 3 then
		local cx, cy = 0, 0
		for _, q in z.points do cx += q.x; cy += q.y end
		cx /= #z.points; cy /= #z.points
		local r = 0
		for _, q in z.points do r = math.max(r, math.sqrt((q.x - cx) ^ 2 + (q.y - cy) ^ 2)) end
		local mid = ((z.zmin or spot.z) + (z.zmax or spot.z)) / 2
		return { x = cx, y = cy, z = mid }, math.min(50, r + 1)
	end
	return { x = spot.x, y = spot.y, z = spot.z }, math.min(50, spot.r or 10)
end

-- A drawn footprint covered with small circles (CoverRadius m, every CoverStep m), each kept inside it or
-- just past its walls: people and cars on the street and pavement around a house are never inside
-- one, as they were inside the single circle around the whole footprint (seen 2026-12-21).
local covers = {} -- spot key -> {circles}
local function insidePoly(pts, x, y)
	local inPoly, j = false, #pts
	for i = 1, #pts do
		local a, b = pts[i], pts[j]
		if (a.y > y) ~= (b.y > y) and x < (b.x - a.x) * (y - a.y) / (b.y - a.y) + a.x then inPoly = not inPoly end
		j = i
	end
	return inPoly
end
local function coverOf(spot, pad)
	local z = spot.zone
	if type(z) ~= "table" or type(z.points) ~= "table" or #z.points < 3 then return nil end
	local key = `{spot.x},{spot.y},{pad}`
	if covers[key] then return covers[key] end
	local pts = z.points
	local minx, miny, maxx, maxy = math.huge, math.huge, -math.huge, -math.huge
	for _, q in pts do
		minx, miny = math.min(minx, q.x), math.min(miny, q.y)
		maxx, maxy = math.max(maxx, q.x), math.max(maxy, q.y)
	end
	local step = Config.CoverStep or 4
	local r = (Config.CoverRadius or 3) + pad
	local mid = ((z.zmin or spot.z) + (z.zmax or spot.z)) / 2
	local out = {}
	local y = miny + step / 2
	while y < maxy + step / 2 do
		local x = minx + step / 2
		while x < maxx + step / 2 do
			if insidePoly(pts, x, y) then table.insert(out, { x = x, y = y, z = mid, r = r }) end
			x += step
		end
		y += step
	end
	if #out == 0 then
		local at, rr = circleOf(spot)
		out = { { x = at.x, y = at.y, z = at.z, r = rr } }
	end
	covers[key] = out
	return out
end
-- The circles to clear for a spot: its footprint's cover, or one circle (no footprint drawn).
local function areasOf(spot, pad)
	local c = coverOf(spot, pad)
	if c then return c end
	local at, r = circleOf(spot)
	return { { x = at.x, y = at.y, z = at.z, r = r + pad } }
end

local told = false
local inside_ = false -- in (or right by) an owned place: cleared every frame
print("[HEADKNOCKA-HOUSING] resident stop: hide_area " .. tostring(type(peds) == "table" and type(peds.hide_area) == "function") .. ", hold_area " .. tostring(type(peds) == "table" and type(peds.hold_area) == "function") .. "; cleaner: world.parts " .. tostring(type(world) == "table" and type(world.parts) == "function"))
local function clearResidents()
	if #owned == 0 then return end
	if type(peds) ~= "table" or type(peds.clear_area) ~= "function" then
		if not told then
			told = true
			print("[HEADKNOCKA-HOUSING] this FasterMP can't take the game's residents away yet (peds.clear_area comes with the BUILD-XELBRIDGE build)")
		end
		return
	end
	local m = me()
	local p = m and player(m.id)
	local here = p and p.pos
	if not here then return false end
	-- the character editor / ped menu shows the new look on a person of the game's: leave everyone be
	local ok, busy = pcall(call, "xel_character", "editing")
	if ok and busy == true then return false end
	local close = false
	inside_ = false
	-- a house a maid is working in: nobody hidden there till she's done (she's a placed person;
	-- a FasterMP before #1458 would hide her as one of the game's)
	local okM, maidsAt = pcall(function() return HK_MAIDS_AT and HK_MAIDS_AT() end)
	if not okM or type(maidsAt) ~= "table" then maidsAt = {} end
	for _, spot in owned do
		local dx, dy = here.x - spot.x, here.y - spot.y
		local maidHere = false
		for _, m in maidsAt do
			if (m.x - spot.x) ^ 2 + (m.y - spot.y) ^ 2 < 40 * 40 then maidHere = true break end
		end
		if not maidHere and math.abs(dx) < 150 and math.abs(dy) < 150 then
			-- dev build from 2026-12-21: keep them, unseen and still, so the game stops making new
			-- ones (taken away, a new one came every 10 s); older builds take them away.
			-- Only inside the footprint: neighbours walking past and the street stay.
			for _, a in areasOf(spot, 0) do
				local at = { x = a.x, y = a.y, z = a.z }
				if type(peds.hide_area) == "function" then pcall(peds.hide_area, a.r, at) else pcall(peds.clear_area, a.r, at) end
			end
			local d2 = dx * dx + dy * dy
			if d2 < Config.ResidentFastRange ^ 2 then close = true end
			if d2 < (Config.ResidentInsideRange or 30) ^ 2 then inside_ = true end
		end
	end
	-- Near an owned place the game makes no people of its own at all (peds.hold_area, dev build
	-- from 2026-12-21): its residents stop coming instead of being taken away each time.
	if close and type(peds.hold_area) == "function" then pcall(peds.hold_area, true) end
	return close
end

-- The game makes a new resident a few seconds after one is taken away (seen in game 2026-12-20:
-- one every 2-10 s, for as long as the player stays). Taking it away often enough that it is gone
-- before it can be seen is the only way on this build: no engine call stops the game making them.
-- Near an owned place: every Config.ResidentFastMs; elsewhere every 2 s.
local nextClear, wasClose = 0, false
on("tick", function()
	local t = now()
	if t < nextClear then return end
	local ok, close = pcall(clearResidents)
	wasClose = ok and close == true
	-- in the house: every frame, so a new resident is gone before it is drawn; near it: every
	-- ResidentFastMs; elsewhere every 2 s
	local hiding = type(peds) == "table" and type(peds.hide_area) == "function"
	nextClear = inside_ and (hiding and t + 0.1 or t) or t + (wasClose and Config.ResidentFastMs or 2000) / 1000
end)

-- Garages: a small blue ring on the ground within 5 m of a garage you may use; at it, E opens it.
local garages = {}

-- The game's own cars (parked ones on the drive, at the kerb, in the yard) go from owned places, as its
-- residents do: car.clear_street takes only what the game made itself. Cars a server or a script made
-- (XEL garages, staff cars), any player's car (one they drive, or a car they took and left there) and
-- the one you sit in always stay. Each game makes its own, so each game clears its own.
local CAN_CARS = type(car) == "table" and type(car.clear_street) == "function"
set_interval(1000, function()
	if not CAN_CARS or Config.ClearCars == false or #owned == 0 then return end
	local m = me()
	local p = m and player(m.id)
	local here = p and p.pos
	if not here then return end
	local extra = Config.CarClearExtra or 1
	for _, spot in owned do
		if (here.x - spot.x) ^ 2 + (here.y - spot.y) ^ 2 < 150 * 150 then
			for _, a in areasOf(spot, extra) do
				pcall(car.clear_street, math.max(1, math.min(100, a.r)), { x = a.x, y = a.y, z = a.z })
			end
		end
	end
	-- where its cars come out: kept clear, so a car taken out never lands on one of the game's
	for _, g in garages do
		if g.cx and (here.x - g.cx) ^ 2 + (here.y - g.cy) ^ 2 < 150 * 150 then
			pcall(car.clear_street, Config.GarageClearRadius or 4, { x = g.cx, y = g.cy, z = g.z })
		end
	end
end)
-- The ring stands beside where the car comes out (Config.GarageRingSide metres to its right), never
-- on it: a car made on top of the player pushes them through the ground (seen 2026-12-21).
net.on("hk_housing:garages", function(list_)
	garages = type(list_) == "table" and list_ or {}
	local side = Config.GarageRingSide or 3
	for _, g in garages do
		local rh = math.rad(g.h or 0)
		g.cx, g.cy = g.x, g.y
		g.x, g.y = g.x + math.cos(rh) * side, g.y + math.sin(rh) * side
	end
end)
local ringOn = false
local nextRing = 0
on("tick", function()
	local t = now()
	if t < nextRing then return end
	nextRing = t + 0.1
	local m = me()
	local p = m and player(m.id)
	local here = p and p.pos
	local best, bd = nil, 1e9
	if here then
		for _, g in garages do
			local d = (g.x - here.x) ^ 2 + (g.y - here.y) ^ 2
			if d < bd and math.abs(g.z - here.z) < 4 then best, bd = g, d end
		end
	end
	if best and bd < 25 then
		pcall(marker.set, "hkgarage", { x = best.x, y = best.y, z = best.z - 0.95, colour = "blue", scale = 1.2, alpha = 0.75 })
		ringOn = true
		if bd < 4 then
			local ok, pressed = pcall(call, "xel_core", "prompt", "hk_garage", "Garage · " .. tostring(best.name or ""))
			if ok and pressed == true then net.emit("hk_housing:do", "garage", best.id) end
		end
	elseif ringOn then
		pcall(marker.clear, "hkgarage")
		ringOn = false
	end
end)

local function toPhone(withCars)
	pcall(call, PHONE, "housing", S, withCars and (cars or false) or nil)
end

net.on("hk_housing:state", function(s)
	if type(s) ~= "table" then return end
	S = { mine = s.mine or {}, sale = s.sale or {}, rent = s.rent or {}, bank = s.bank or "-" }
	toPhone(false)
	pins()
end)

net.on("hk_housing:cars", function(list_)
	cars = type(list_) == "table" and list_ or {}
	toPhone(true)
end)

net.on("hk_housing:refreshcars", function()
	net.emit("hk_housing:do", "cars")
end)

net.on("hk_housing:waypoint", function(x, y, z)
	if type(x) == "number" and type(y) == "number" and type(map) == "table" and type(map.waypoint) == "function" then
		pcall(map.waypoint, x, y, tonumber(z) or 0)
		ui.notify("Waypoint set", 2000)
	end
end)

-- HEADKNOCKA-PHONES's screen asks: call("HEADKNOCKA-HOUSING", "phone", what, arg).
-- what: open, cars, waypoint, lock, unlock, buy, rent, sell, keys (a property id),
-- carwaypoint, recall (a vehicle id).
local ALLOWED = { open = true, cars = true, waypoint = true, lock = true, unlock = true, buy = true, rent = true,
	sell = true, keys = true, carwaypoint = true, recall = true, manage = true }
provide("phone", function(what, arg)
	if type(what) ~= "string" or not ALLOWED[what] then return false end
	if what == "cars" then cars = nil end
	net.emit("hk_housing:do", what, arg)
	return true
end)

net.emit("hk_housing:do", "open")
