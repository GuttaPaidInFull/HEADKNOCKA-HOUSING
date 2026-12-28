-- HEADKNOCKA-HOUSING (c) 2026 HEADKNOCKA Scripts (Gutta). Licensed under the HEADKNOCKA Scripts License: see LICENSE. Not to be shared or re-released.
-- HEADKNOCKA-HOUSING (server): the game's own houses and buildings as properties.
-- Doors are real doors (their ids from `doorprobe`), locked and unlocked through the server's
-- door policy. Each door, the storage and the garage are XEL places, so XEL draws the E prompt.
-- Money, stashes and vehicles go through XEL, which checks them on the server.

local DAY = 86400
local props = store.get("props") or {} -- id -> property
local nextId = tonumber(store.get("nextId")) or 1
local editing = {} -- staff source -> property id being set up
-- Third eye (target.add, FasterMP 197+) in place of XEL's E prompts; see the "Third eye" section.
EYE = Config.ThirdEye ~= false and type(target) == "table" and type(target.add) == "function"
eyeSyncRef = nil -- set by the "Third eye" section; places and doors call it when they change

-- Car keys: vehicle id (text) -> { owner = citizenid, keys = { [citizenid] = name } }. Whoever holds
-- one opens the owner's house garages and takes that car out when it's parked there.
local carKeys = store.get("carKeys") or {}

local function save()
	store.set("props", props)
	store.set("carKeys", carKeys)
	store.set("nextId", nextId)
end

local function money(n)
	return XEL.money(math.floor(tonumber(n) or 0))
end

local function when(t)
	return os.date("!" .. Config.DateFormat, math.floor(t + Config.TimeOffsetHours * 3600))
end

---------------------------------------------------------------------------
-- Doors
---------------------------------------------------------------------------

-- The door functions are SINKSINK.* on SinkSink and SixM.* on FasterMP.
local DoorApi = (type(SINKSINK) == "table" and SINKSINK) or (type(SixM) == "table" and SixM) or {}
local canLock = type(DoorApi.SetDoorLocked) == "function"
if not canLock then
	print("[HEADKNOCKA-HOUSING] No door API (needs an empty-world server): doors won't lock.")
end

-- On a restart the old copy's door rules are let go a moment after this copy starts,
-- so "another resource controls this door" is retried for a few seconds before it's reported.
local wantDoor = {} -- id -> the newest lock state asked for (a retry uses it, not an older one)
local function setDoor(id, locked, tries)
	if canLock and type(id) == "string" then
		if tries == nil then wantDoor[id] = locked else locked = wantDoor[id] end
		local ok, err = pcall(DoorApi.SetDoorLocked, id, locked)
		if not ok then
			tries = tries or 0
			if string.find(tostring(err), "another resource", 1, true) and tries < 5 then
				set_timeout(1000, function() setDoor(id, locked, tries + 1) end)
			else
				print("[HEADKNOCKA-HOUSING] door " .. id .. ": " .. tostring(err))
			end
		end
	end
end

-- A door entry can hold several of the game's doors (double doors): one E spot for all.
local function idsOf(d)
	return (type(d.ids) == "table" and #d.ids > 0) and d.ids or { d.id }
end

local function setDoors(d, locked)
	for _, id in idsOf(d) do
		setDoor(id, locked)
	end
end

-- Locking from E swings the door shut first (held closed for a moment), then locks it,
-- so a door left open doesn't lock standing open. A second press before it locks wins.
local canSwing = type(DoorApi.SetDoorOpen) == "function"
local swinging = {} -- door entry -> press number
local CLOSE_MS = 1200
local function closeThenLock(d)
	if not canSwing then return setDoors(d, true) end
	local n = (swinging[d] or 0) + 1
	swinging[d] = n
	for _, id in idsOf(d) do pcall(DoorApi.SetDoorOpen, id, 0) end
	set_timeout(CLOSE_MS, function()
		if swinging[d] ~= n then return end
		swinging[d] = nil
		for _, id in idsOf(d) do pcall(DoorApi.SetDoorOpen, id, nil) end
		if d.locked ~= false then setDoors(d, true) end
	end)
end

local function openDoors(d)
	if swinging[d] then
		swinging[d] = nil
		for _, id in idsOf(d) do pcall(DoorApi.SetDoorOpen, id, nil) end
	end
	setDoors(d, false)
end

-- Unowned places are the game's own: no rule, so its residents, its lock and its break-in
-- (pick / force) prompts are back. Owned ones keep each door as its owner left it.
local function applyDoors(p)
	for _, d in p.doors do
		if p.owner == nil then setDoors(d, nil) else setDoors(d, d.locked ~= false) end
	end
end

for _, p in props do
	applyDoors(p)
end

---------------------------------------------------------------------------
-- Who may do what
---------------------------------------------------------------------------

local function ownedBy(cid)
	local n = 0
	for _, p in props do
		if p.owner == cid then n += 1 end
	end
	return n
end

local function hasAccess(player, p)
	return player ~= nil and p.owner ~= nil and (p.owner == player.citizenid or (p.keys or {})[player.citizenid] ~= nil)
end

local function isOwner(player, p)
	return player ~= nil and p.owner ~= nil and p.owner == player.citizenid
end

local function stashId(p)
	return "hk_prop:" .. p.id .. ":" .. tostring(p.gen or 1)
end

---------------------------------------------------------------------------
-- What the phone shows
---------------------------------------------------------------------------

local function brief(p, player)
	return {
		id = p.id, name = p.name, area = p.area, kind = p.kind,
		price = p.price, rent = p.rent, storage = p.storage,
		doors = #p.doors, garage = p.garage ~= nil,
		at = p.doors[1] and { x = p.doors[1].x, y = p.doors[1].y, z = p.doors[1].z } or nil,
		mode = p.mode, mine = isOwner(player, p), key = hasAccess(player, p) and not isOwner(player, p),
		ownerName = p.ownerName, paidUntil = p.paidUntil and when(p.paidUntil) or nil,
		locked = (function()
			local n = 0
			for _, d in p.doors do
				if d.locked ~= false then n += 1 end
			end
			return n
		end)(),
		keys = (function()
			local out = {}
			for _, k in p.keys or {} do table.insert(out, k) end
			return out
		end)(),
	}
end

local function stateFor(player)
	local mine, sale, rent = {}, {}, {}
	for _, p in props do
		if #p.doors > 0 and not p.draft then
			if hasAccess(player, p) then
				table.insert(mine, brief(p, player))
			elseif p.owner == nil then
				if (p.price or 0) > 0 then table.insert(sale, brief(p, player)) end
				if (p.rent or 0) > 0 then table.insert(rent, brief(p, player)) end
			end
		end
	end
	local byName = function(a, b) return a.name < b.name end
	table.sort(mine, byName)
	table.sort(sale, function(a, b) return a.price < b.price end)
	table.sort(rent, function(a, b) return a.rent < b.rent end)
	return { mine = mine, sale = sale, rent = rent, bank = money(player:getMoney("bank")) }
end

-- Owned places, for every game to clear the game's own residents out of (client.luau).
local function ownedSpots()
	local out = {}
	for _, p in props do
		if p.owner and not p.draft then
			local at = p.storage_at or p.doors[1]
			if at then
				table.insert(out, { x = at.x, y = at.y, z = at.z, r = Config.ResidentRadius or 10, zone = p.zone })
			end
		end
	end
	return out
end

-- The game's own residents leave a place once a player owns it. The server sees the people the
-- games share (`objects()`, ambient ones), so every 2 s it takes away those inside an owned
-- place's footprint, or near its storage spot. (A game's FiveM calls for this don't exist in a
-- native resource: this used to be in client.luau and never ran.)
local function insideZone(zone, x, y, z)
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

local function clearResidents()
	local spots = ownedSpots()
	if #spots == 0 then return end
	for _, o in objects() do
		if o.kind == "ped" and o.ambient and o.pos then
			local c = o.pos
			for _, spot in spots do
				local hit
				if type(spot.zone) == "table" then
					hit = insideZone(spot.zone, c.x, c.y, c.z)
				else
					local dx, dy, dz = c.x - spot.x, c.y - spot.y, c.z - spot.z
					hit = dx * dx + dy * dy <= spot.r * spot.r and math.abs(dz) < 4
				end
				if hit then
					pcall(remove_object, o.id)
					break
				end
			end
		end
	end
end
set_interval(2000, function() pcall(clearResidents) end)

-- Someone gave this player a key to one of the owner's cars: the owner's house garages open for them
-- (the car is only theirs to take out; see hk_housing:gardo).
local function carKeyFor(player, p)
	if not player or not p.owner then return false end
	for _, k in carKeys do
		if k.owner == p.owner and k.keys[player.citizenid] then return true end
	end
	return false
end
local function garageAccess(player, p)
	return hasAccess(player, p) or carKeyFor(player, p)
end

-- The garage spots this player may use: a blue ring within 5 m and E opens the garage (client.luau).
local function garagesFor(player)
	local out = {}
	for _, p in props do
		if p.garage and not p.draft and garageAccess(player, p) then
			table.insert(out, { id = p.id, x = p.garage.x, y = p.garage.y, z = p.garage.z, h = p.garage.heading or 0, name = p.nick or p.name })
		end
	end
	return out
end

local function push(player)
	if player and player.source then
		net.emit(player.source, "hk_housing:state", stateFor(player))
		net.emit(player.source, "hk_housing:owned", ownedSpots())
		net.emit(player.source, "hk_housing:garages", garagesFor(player))
	end
end

local function pushAll()
	for _, pl in XEL.getPlayers() do
		push(pl)
	end
end

---------------------------------------------------------------------------
-- Buying, renting, selling
---------------------------------------------------------------------------

local function takeOver(p, player, mode)
	p.owner, p.ownerName, p.mode = player.citizenid, player.fullname, mode
	p.keys = {}
	p.gen = (p.gen or 1) + 1 -- a new owner starts with empty storage
	for _, d in p.doors do d.locked = true end
	applyDoors(p)
	save()
end

-- Cars parked in a house's garage when the house is sold, lost or taken back move to the city's
-- garage (Config.ReleaseGarage), so the next owner's garage starts empty and nobody's car is stuck
-- under a house that isn't theirs. Owner and key holders alike; works with them offline.
local function moveGarageCars(p, cids)
	local here = "hk:" .. p.id
	local to = Config.ReleaseGarage or "central"
	XEL.thread(function()
		for _, cid in cids do
			local ok, list = pcall(XEL.call, "vehicle.list", cid)
			if ok and type(list) == "table" then
				for _, v in list do
					if type(v) == "table" and v.state == "stored" and v.garage == here then
						-- XEL has no "move a stored car": impound with no fee, then release to the city garage
						pcall(XEL.vehicles.impound, v.id, 0, "Moved from " .. tostring(p.name))
						pcall(XEL.vehicles.release, v.id, to)
						print(`[HEADKNOCKA-HOUSING] {p.name}: {v.label or v.plate} moved to {to}`)
						local pl = XEL.getPlayerByCitizenId and XEL.getPlayerByCitizenId(cid)
						if pl then pcall(function() pl:notify(`{v.label or "Your car"} ({v.plate}) was moved from {p.name}'s garage to the city garage.`, "inform", 8000) end) end
					end
				end
			end
		end
	end)
end

local function release(p, player)
	-- Furniture, maid and the cleaner's hides go with the owner (manage.luau pays the furniture back).
	if type(HK) == "table" and type(HK.onRelease) == "function" then pcall(HK.onRelease, p, player) end
	if p.garage and p.owner then
		local cids = { p.owner }
		for cid in p.keys or {} do table.insert(cids, cid) end
		pcall(moveGarageCars, p, cids)
	end
	p.owner, p.ownerName, p.mode, p.paidUntil, p.keys = nil, nil, nil, nil, {}
	applyDoors(p)
	save()
end

local function buy(player, p)
	if p.owner then return player:notify("Somebody already lives here.", "error") end
	if (p.price or 0) <= 0 then return player:notify("This place isn't for sale.", "error") end
	if ownedBy(player.citizenid) >= Config.MaxOwned then
		return player:notify(`You can have {Config.MaxOwned} places at most.`, "error")
	end
	if not player:confirm(`Buy {p.name}?`, `{money(p.price)} from your bank. Yours to keep, with {#p.doors} door(s) and {p.storage} kg of storage.`) then return end
	if p.owner then return player:notify("Somebody was quicker.", "error") end
	local ok = player:removeMoney("bank", p.price, "Bought " .. p.name)
	if not ok then return player:notify("Not enough in the bank.", "error") end
	takeOver(p, player, "own")
	player:notify(`{p.name} is yours. Its doors are locked; hold Alt at a door to lock or unlock it.`, "success", 8000)
	pushAll()
end

local function rent(player, p)
	if p.owner then return player:notify("Somebody already lives here.", "error") end
	if (p.rent or 0) <= 0 then return player:notify("This place isn't for rent.", "error") end
	if ownedBy(player.citizenid) >= Config.MaxOwned then
		return player:notify(`You can have {Config.MaxOwned} places at most.`, "error")
	end
	if not player:confirm(`Rent {p.name}?`, `{money(p.rent)} now from your bank, then every {Config.RentDays} days while you play.`) then return end
	if p.owner then return player:notify("Somebody was quicker.", "error") end
	local ok = player:removeMoney("bank", p.rent, "Rent " .. p.name)
	if not ok then return player:notify("Not enough in the bank.", "error") end
	takeOver(p, player, "rent")
	p.paidUntil = os.time() + Config.RentDays * DAY
	save()
	player:notify(`You rent {p.name} until {when(p.paidUntil)}.`, "success", 8000)
	pushAll()
end

local function sell(player, p)
	if not isOwner(player, p) then return end
	if p.mode == "rent" then
		if not player:confirm(`Move out of {p.name}?`, "The rent stops and you hand the keys back. What's in storage stays behind; furniture you placed is sold back for half.") then return end
		release(p, player)
		player:notify(`You moved out of {p.name}.`, "inform")
	else
		local back = math.floor((p.price or 0) * Config.SellBack)
		if not player:confirm(`Sell {p.name}?`, `{money(back)} to your bank. What's in storage stays behind; furniture is sold back for half.`) then return end
		if not isOwner(player, p) then return end
		release(p, player)
		player:addMoney("bank", back, "Sold " .. p.name)
		player:notify(`Sold {p.name} for {money(back)}.`, "success")
	end
	pushAll()
end

-- Rent comes due while they play; offline it waits. Too long overdue and the place is let go.
local function collectRent(p)
	if p.mode ~= "rent" or not p.paidUntil then return end
	local t = os.time()
	if t < p.paidUntil then return end
	local tenant = XEL.getPlayerByCitizenId(p.owner)
	if tenant then
		local ok = tenant:removeMoney("bank", p.rent, "Rent " .. p.name)
		if ok then
			p.paidUntil += Config.RentDays * DAY
			save()
			tenant:notify(`Rent for {p.name} paid: {money(p.rent)}. Next on {when(p.paidUntil)}.`, "inform", 7000)
			return
		end
		tenant:notify(`Rent for {p.name} is due ({money(p.rent)}) and your bank can't cover it.`, "error", 8000)
	end
	if t > p.paidUntil + Config.RentGrace * DAY then
		local name = p.name
		release(p)
		if tenant then tenant:notify(`You lost {name}: the rent wasn't paid.`, "error", 10000) end
	end
end

set_interval(5 * 60 * 1000, function()
	for _, p in props do collectRent(p) end
end)
XEL.on("playerLoaded", function(player)
	for _, p in props do
		if p.owner == player.citizenid then collectRent(p) end
	end
	set_timeout(3000, function() push(XEL.getPlayer(player.source)) end)
end)

---------------------------------------------------------------------------
-- Doors, keys, storage, garage
---------------------------------------------------------------------------

local function setAll(player, p, locked)
	if not hasAccess(player, p) then return end
	for _, d in p.doors do d.locked = locked end
	applyDoors(p)
	save()
	player:notify(`{p.name}: every door {locked and "locked" or "unlocked"}.`, "inform")
	push(player)
end

local function keysMenu(player, p)
	if not isOwner(player, p) then return end
	local items = {}
	for cid, k in p.keys or {} do
		table.insert(items, { label = "Take back: " .. k.name, value = "take:" .. cid })
	end
	table.insert(items, { label = "Give a key to someone next to me", value = "give" })
	local pick = player:menu({ title = "Keys: " .. p.name, items = items })
	if pick == "give" then
		local count = 0
		for _ in p.keys or {} do count += 1 end
		if count >= Config.MaxKeys then return player:notify(`{Config.MaxKeys} keys at most.`, "error") end
		local near = XEL.nearbyPlayers(player.source, 3)
		if #near == 0 then return player:notify("Nobody is next to you.", "error") end
		local who = {}
		for _, o in near do table.insert(who, { label = o.fullname, value = o.source }) end
		local src = player:menu({ title = "Give a key to", items = who })
		local other = src and XEL.getPlayer(src)
		if not other or not isOwner(player, p) then return end
		p.keys = p.keys or {}
		p.keys[other.citizenid] = { name = other.fullname, cid = other.citizenid }
		save()
		player:notify(`{other.fullname} has a key to {p.name}.`, "success")
		other:notify(`{player.fullname} gave you a key to {p.name}.`, "success", 7000)
		push(other)
	elseif type(pick) == "string" and pick:sub(1, 5) == "take:" then
		local cid = pick:sub(6)
		local k = (p.keys or {})[cid]
		if k then
			p.keys[cid] = nil
			save()
			player:notify(`Took {k.name}'s key back.`, "inform")
			local other = XEL.getPlayerByCitizenId(cid)
			if other then
				other:notify(`Your key to {p.name} was taken back.`, "inform")
				push(other)
			end
		end
	end
	push(player)
end

local function garageName(p)
	return "hk:" .. p.id
end

-- The garage panel (html/manage.js, "gar_*"): cars parked here, in your other garages (brought here for
-- Config.DeliveryFee), out on the road (brought back here for Config.RecallFee) and impounded.
local function garageData(player, p)
	local list = player:getVehicles() or {}
	local here, elsewhere, out, impound = {}, {}, {}, {}
	for _, v in list do
		local car_ = { id = v.id, label = v.label or v.model, plate = v.plate, km = math.floor((v.odometer or 0) / 100) / 10 }
		if v.state == "stored" and v.garage == garageName(p) then
			table.insert(here, car_)
		elseif v.state == "stored" then
			local home = type(v.garage) == "string" and v.garage:sub(1, 3) == "hk:" and props[v.garage:sub(4)]
			car_.where = home and (home.nick or home.name) or (tostring(v.garage):gsub("^%l", string.upper))
			table.insert(elsewhere, car_)
		elseif v.state == "out" then
			table.insert(out, car_)
		elseif v.state == "impound" then
			car_.fee = v.fee
			table.insert(impound, car_)
		end
	end
	-- the keys to each of your cars, and the cars others gave you a key to
	for _, group in { here, elsewhere, out, impound } do
		for _, c in group do
			local k = carKeys[tostring(c.id)]
			if k then
				c.keys = {}
				for cid, n in k.keys do table.insert(c.keys, { cid = cid, name = n }) end
			end
		end
	end
	local shared = {}
	for vid, k in carKeys do
		if k.keys[player.citizenid] then
			local ok, v = pcall(XEL.vehicles.get, tonumber(vid))
			if ok and type(v) == "table" and v.citizenid ~= player.citizenid then
				local home = type(v.garage) == "string" and v.garage:sub(1, 3) == "hk:" and props[v.garage:sub(4)]
				table.insert(shared, { id = v.id, label = v.label or v.model, plate = v.plate, state = v.state,
					here = v.state == "stored" and v.garage == garageName(p),
					where = home and (home.nick or home.name) or (tostring(v.garage or ""):gsub("^%l", string.upper)) })
			end
		end
	end
	local nearby = {}
	for _, o in XEL.nearbyPlayers(player.source, 5) or {} do
		if o.citizenid ~= player.citizenid then table.insert(nearby, { cid = o.citizenid, name = o.fullname }) end
	end
	local okp, pos = pcall(function() return player:position() end)
	return {
		shared = shared, nearby = nearby, houseKey = hasAccess(player, p), maxKeys = Config.MaxCarKeys or 4,
		id = p.id, name = p.nick or p.name, slots = Config.GarageSlots, delivery = Config.DeliveryFee or 100,
		recall = Config.RecallFee or 250, here = here, elsewhere = elsewhere, out = out, impound = impound,
		bank = money(player:getMoney("bank")),
		onSpot = okp and pos and (pos.x - p.garage.x) ^ 2 + (pos.y - p.garage.y) ^ 2 < 2.5 * 2.5 and math.abs(pos.z - p.garage.z) < 3 or false,
	}
end

local function garageMenu(player, p)
	if not garageAccess(player, p) or not p.garage then return end
	net.emit(player.source, "hk_housing:garage", garageData(player, p))
end

-- What the garage panel asks: park, take out, bring a car here, recall one that's out.
net.limit("hk_housing:gardo", 10, 5000)
net.on("hk_housing:gardo", function(src, pid, what, id)
	local player = XEL.getPlayer(src)
	local p = type(pid) == "string" and props[pid] or nil
	if not player or not p or not p.garage or type(what) ~= "string" then return end
	XEL.thread(function()
		if not garageAccess(player, p) then return player:notify("Locked.", "inform") end
		local ok0, pos = pcall(function() return player:position() end)
		if not ok0 or not pos or (pos.x - p.garage.x) ^ 2 + (pos.y - p.garage.y) ^ 2 > 12 * 12 then
			return player:notify("Go back to the garage.", "error")
		end
		local function again() net.emit(src, "hk_housing:garage", garageData(player, p)) end
		local function closePanel() net.emit(src, "hk_housing:garage", nil) end
		local houseKey = hasAccess(player, p)
		if not houseKey and what ~= "take" then return player:notify("You only have a key to a car here.", "inform") end
		if what == "park" then
			local here = 0
			for _, v in player:getVehicles() or {} do
				if v.state == "stored" and v.garage == garageName(p) then here += 1 end
			end
			if here >= Config.GarageSlots then player:notify(`This garage holds {Config.GarageSlots} cars.`, "error") return again() end
			local ok, why = XEL.vehicles.store(player, garageName(p))
			if ok then player:notify("Parked.", "success") else player:notify("Couldn't park: " .. tostring(why or "no car of yours here"), "error") end
			return again()
		end
		local who = nil
		if what == "givekey" or what == "takekey" then
			who = type(id) == "table" and id.cid
			id = type(id) == "table" and id.id or nil
		end
		id = tonumber(id)
		if not id then return end
		local mine
		for _, v in player:getVehicles() or {} do if v.id == id then mine = v break end end
		if not mine then
			-- a car someone gave you a key to, parked in this garage
			local k = carKeys[tostring(id)]
			if what == "take" and k and k.keys[player.citizenid] then
				local ok, v = pcall(XEL.vehicles.get, id)
				if ok and type(v) == "table" and v.state == "stored" and v.garage == garageName(p) then mine = v end
			end
			if not mine then return player:notify("That isn't your car.", "error") end
		end
		if what == "givekey" or what == "takekey" then
			if type(who) ~= "string" then return end
			local key = tostring(id)
			if what == "takekey" then
				local k = carKeys[key]
				if k and k.keys[who] then
					local n = k.keys[who]
					k.keys[who] = nil
					if next(k.keys) == nil then carKeys[key] = nil end
					save()
					player:notify(`Took {n}'s key to the {mine.label or "car"} back.`, "inform")
					local other = XEL.getPlayerByCitizenId(who)
					if other then
						other:notify(`Your key to {player.fullname}'s {mine.label or "car"} was taken back.`, "inform")
						push(other)
					end
				end
				return again()
			end
			local other = XEL.getPlayerByCitizenId(who)
			if not other then return player:notify("They aren't here.", "error") end
			local okq, opos = pcall(function() return other:position() end)
			if not okq or not opos or (opos.x - pos.x) ^ 2 + (opos.y - pos.y) ^ 2 > 6 * 6 then return player:notify("Stand next to them.", "error") end
			carKeys[key] = carKeys[key] or { owner = player.citizenid, keys = {} }
			local count = 0
			for _ in carKeys[key].keys do count += 1 end
			if count >= (Config.MaxCarKeys or 4) then player:notify(`{Config.MaxCarKeys or 4} keys at most.`, "error") return again() end
			carKeys[key].keys[who] = other.fullname
			save()
			push(other)
			player:notify(`{other.fullname} has a key to your {mine.label or "car"}.`, "success")
			other:notify(`{player.fullname} gave you a key to their {mine.label or "car"} ({mine.plate}).`, "success", 7000)
			return again()
		end
		if what == "recall" then
			if mine.state ~= "out" then return again() end
			local fee = Config.RecallFee or 250
			if fee > 0 and not player:removeMoney("bank", fee, "Car brought back to " .. p.name) then
				player:notify("Not enough in the bank.", "error") return again()
			end
			local ok, why = XEL.vehicles.recall(id, garageName(p))
			if not ok then
				if fee > 0 then player:addMoney("bank", fee, "Car recall refund") end
				player:notify("Couldn't bring it back: " .. tostring(why), "error")
			else
				player:notify(`{mine.label or "Your car"} is parked here now.`, "success")
			end
			return again()
		end
		if what ~= "take" and what ~= "bring" then return end
		if mine.state ~= "stored" then return again() end
		-- standing where the car comes out: it would be made on top of them
		if (pos.x - p.garage.x) ^ 2 + (pos.y - p.garage.y) ^ 2 < 2.5 * 2.5 and math.abs(pos.z - p.garage.z) < 3 then
			player:notify("Step off the spot where the car comes out first.", "error")
			return again()
		end
		local fee = 0
		if mine.garage ~= garageName(p) then
			fee = Config.DeliveryFee or 100
			if fee > 0 and not player:removeMoney("bank", fee, "Car delivered to " .. p.name) then
				player:notify("Not enough in the bank for the delivery.", "error") return again()
			end
		end
		local ok, why = XEL.vehicles.takeOut(player, id, { at = { x = p.garage.x, y = p.garage.y, z = p.garage.z }, heading = p.garage.heading or 0 })
		if not ok then
			if fee > 0 then player:addMoney("bank", fee, "Car delivery refund") end
			player:notify("Couldn't take it out: " .. tostring(why), "error")
			return again()
		end
		closePanel()
	end)
end)

local function forSaleMenu(player, p)
	local items = {}
	if (p.price or 0) > 0 then table.insert(items, { label = "Buy", right = money(p.price), value = "buy" }) end
	if (p.rent or 0) > 0 then table.insert(items, { label = "Rent", right = money(p.rent) .. " / " .. Config.RentDays .. " days", value = "rent" }) end
	if #items == 0 then return player:notify("Locked.", "inform") end
	local pick = player:menu({ title = p.name, items = items })
	if pick == "buy" then buy(player, p) elseif pick == "rent" then rent(player, p) end
end

XEL.registerPlaceType("hk_door", { label = "Property door", prompt = "Door", radius = Config.DoorRadius, blip = false,
	description = "A door of a HEADKNOCKA-HOUSING property (made with /property door)" }, function(player, place)
	local p = props[place.data and place.data.prop]
	local d = nil
	if p then
		local want = place.data.door
		for i, q in p.doors do
			if q.id == want or i == want then d = q break end
		end
	end
	if not d then return end
	if p.draft then return player:notify("Not on the market yet.", "inform") end
	if not p.owner then return forSaleMenu(player, p) end
	if not hasAccess(player, p) then
		return player:notify(d.locked ~= false and "Locked." or "Somebody lives here.", "inform")
	end
	d.locked = d.locked == false
	if d.locked then closeThenLock(d) else openDoors(d) end
	save()
	player:notify(`{d.label}: {d.locked and "locked" or "unlocked"}.`, "inform", 2500)
end)

XEL.registerPlaceType("hk_storage", { label = "Property storage", prompt = "Storage", radius = Config.DoorRadius, blip = false,
	description = "Storage of a HEADKNOCKA-HOUSING property (made with /property storage)" }, function(player, place)
	local p = props[place.data and place.data.prop]
	if not p then return end
	if not hasAccess(player, p) then return player:notify("Locked.", "inform") end
	player:openStash(stashId(p), { label = p.name, slots = Config.StorageSlots, maxWeight = math.floor((p.storage or 50) * 1000) })
end)

XEL.registerPlaceType("hk_garage", { label = "Property garage", prompt = "Garage", radius = 3, blip = false,
	description = "Garage of a HEADKNOCKA-HOUSING property (made with /property garage)" }, function(player, place)
	local p = props[place.data and place.data.prop]
	if not p then return end
	if not hasAccess(player, p) then return player:notify("Locked.", "inform") end
	garageMenu(player, p)
end)

---------------------------------------------------------------------------
-- The phone (Properties and Garage tiles, client.luau)
---------------------------------------------------------------------------

net.limit("hk_housing:do", 12, 10000)
net.on("hk_housing:do", function(src, what, arg)
	local player = XEL.getPlayer(src)
	if not player or type(what) ~= "string" then return end
	XEL.thread(function()
		local p = type(arg) == "string" and props[arg] or nil
		if what == "open" then
			push(player)
		elseif what == "waypoint" and p then
			local at = p.doors[1] or p.storage_at
			if at then net.emit(src, "hk_housing:waypoint", at.x, at.y, at.z) end
		elseif what == "lock" and p then setAll(player, p, true)
		elseif what == "unlock" and p then setAll(player, p, false)
		elseif what == "buy" and p then buy(player, p)
		elseif what == "rent" and p then rent(player, p)
		elseif what == "sell" and p then sell(player, p)
		elseif what == "keys" and p then keysMenu(player, p)
		elseif what == "garage" and p and p.garage then
			-- E at the garage's blue ring
			local ok, pos = pcall(function() return player:position() end)
			if not ok or not pos or (pos.x - p.garage.x) ^ 2 + (pos.y - p.garage.y) ^ 2 > 64 then return end
			if not garageAccess(player, p) then return player:notify("Locked.", "inform") end
			garageMenu(player, p)
		elseif what == "manage" and p and type(HK) == "table" and HK.openManage then HK.openManage(player, p)
		elseif what == "cars" then
			local out = {}
			for _, v in player:getVehicles() or {} do
				local where
				if v.state == "out" then where = "Out"
				elseif v.state == "impound" then where = "Impounded (" .. money(v.fee) .. ")"
				else
					local home = type(v.garage) == "string" and v.garage:sub(1, 3) == "hk:" and props[v.garage:sub(4)]
					where = "Parked at " .. (home and home.name or tostring(v.garage))
				end
				table.insert(out, { id = v.id, label = v.label, plate = v.plate, state = v.state, where = where })
			end
			net.emit(src, "hk_housing:cars", out)
		elseif what == "carwaypoint" and type(arg) == "number" then
			local v = XEL.vehicles.get(arg)
			if not v or v.citizenid ~= player.citizenid then return end
			local at = nil
			if v.state == "out" then
				at = v.position
			elseif type(v.garage) == "string" and v.garage:sub(1, 3) == "hk:" then
				local home = props[v.garage:sub(4)]
				at = home and home.garage
			end
			if at then
				net.emit(src, "hk_housing:waypoint", at.x, at.y, at.z)
			else
				player:notify("No place to mark for that car yet.", "inform")
			end
		elseif what == "recall" and type(arg) == "number" then
			local v = XEL.vehicles.get(arg)
			if not v or v.citizenid ~= player.citizenid or v.state ~= "out" then
				return player:notify("That car isn't out.", "inform")
			end
			local garage = v.garage
			for _, h in props do
				if h.garage and hasAccess(player, h) then garage = garageName(h) break end
			end
			if not player:confirm(`Bring {v.label} back?`, `{money(Config.RecallFee)} from your bank. It goes back to its garage.`) then return end
			if not player:removeMoney("bank", Config.RecallFee, "Car recall") then return player:notify("Not enough in the bank.", "error") end
			local ok, why = XEL.vehicles.recall(v.id, garage)
			if ok then player:notify(v.label .. " is back in the garage.", "success")
			else
				player:addMoney("bank", Config.RecallFee, "Car recall refund")
				player:notify("Couldn't bring it back: " .. tostring(why), "error")
			end
			net.emit(src, "hk_housing:refreshcars")
		end
	end)
end)

---------------------------------------------------------------------------
-- Staff: /property
---------------------------------------------------------------------------

local HELP = "/housingcreator is the easy way. /property add | door <id from doorprobe> [label] | storage | garage | select <id> | info | list | price <id> <price> <rent> | evict <id> | delete <id>"

local function here(who)
	local pos = who:position()
	local me = who.source and player(who.source) or nil
	return pos, (me and tonumber(me.heading)) or 0
end

-- One XEL place per role ("storage", "garage", "d:<door id>"): setting a role again moves it.
local function dropPlace(p, role)
	p.slot = p.slot or {}
	local old = p.slot[role]
	if old then
		pcall(XEL.removePlace, old)
		p.slot[role] = nil
		for i = #(p.places or {}), 1, -1 do
			if p.places[i] == old then table.remove(p.places, i) end
		end
	end
end

local function place(p, kind, role, label, at, heading, data)
	dropPlace(p, role)
	if EYE then
		-- The third eye uses the spot (kept on the property by the caller); no E prompt.
		if eyeSyncRef then set_timeout(50, function() if props[p.id] then eyeSyncRef(p) end end) end
		return true
	end
	local made = XEL.addPlace({ type = kind, name = p.id .. ":" .. role, label = label, x = at.x, y = at.y, z = at.z, heading = heading, data = data })
	if type(made) == "table" and made.id then
		p.places = p.places or {}
		table.insert(p.places, made.id)
		p.slot[role] = made.id
		return true
	end
	return false
end

XEL.registerCommand("property", {
	help = "Set up houses and buildings (staff)",
	group = Config.StaffGroup,
	args = { { name = "action", type = "string" }, { name = "rest", type = "text", optional = true } },
}, function(ctx, args)
	local staff = ctx.player
	if not staff then return ctx.reply("/property is used in game, standing at the place.") end
	local words = {}
	for w in tostring(args.rest or ""):gmatch("%S+") do table.insert(words, w) end
	local action = tostring(args.action):lower()
	local p = props[editing[ctx.source] or ""]

	if action == "add" then
		local v = staff:input({ title = "New property", fields = {
			{ name = "name", label = "Name (e.g. Ocean Drive Villa)", type = "text", required = true, max = 40 },
			{ name = "area", label = "Area (e.g. Ocean Beach)", type = "text", required = true, max = 30 },
			{ name = "kind", label = "House or Apartment", type = "text", required = true, max = 20 },
			{ name = "price", label = "Price to buy (0 = not for sale)", type = "number", min = 0, required = true },
			{ name = "rent", label = "Rent per week (0 = not for rent)", type = "number", min = 0, required = true },
			{ name = "storage", label = "Storage in kg", type = "number", min = 10, max = 2000, required = true },
		} })
		if not v then return end
		local id = "p" .. nextId
		nextId += 1
		props[id] = { id = id, name = v.name, area = v.area, kind = v.kind, price = math.floor(v.price), rent = math.floor(v.rent),
			storage = math.floor(v.storage), doors = {}, keys = {}, places = {}, gen = 1 }
		editing[ctx.source] = id
		save()
		return ctx.reply(`{id} "{v.name}" made. Now at each of its doors: run doorprobe 5 in the console, then /property door <id> [label].`)
	elseif action == "select" then
		if not props[words[1] or ""] then return ctx.reply("No property " .. tostring(words[1]) .. ". /property list") end
		editing[ctx.source] = words[1]
		return ctx.reply("Setting up " .. words[1] .. " " .. props[words[1]].name)
	elseif action == "list" then
		local lines = {}
		for id, q in props do
			table.insert(lines, `{id} {q.name} ({#q.doors} doors{q.garage and ", garage" or ""}) {q.owner and ("owner " .. tostring(q.ownerName)) or "free"}`)
		end
		table.sort(lines)
		return ctx.reply(#lines > 0 and table.concat(lines, "\n") or "No properties yet. /property add")
	end

	if not p then return ctx.reply("Pick one first: /property add or /property select <id>. " .. HELP) end

	if action == "door" then
		local id = tostring(words[1] or ""):lower():gsub("^0x", "")
		if not id:match("^%x+$") or #id ~= 16 then return ctx.reply("A door id is 16 hex digits, as doorprobe shows it.") end
		for _, q in props do
			for _, d in q.doors do
				if d.id == id then return ctx.reply("That door is already part of " .. q.name) end
			end
		end
		local at, heading = here(staff)
		local label = #words > 1 and table.concat(words, " ", 2) or (#p.doors == 0 and "Front door" or ("Door " .. (#p.doors + 1)))
		table.insert(p.doors, { id = id, label = label, x = at.x, y = at.y, z = at.z, locked = true })
		place(p, "hk_door", "d:" .. id, p.name .. " · " .. label, at, heading, { prop = p.id, door = id })
		applyDoors(p)
		save()
		pushAll()
		return ctx.reply(`{label} added to {p.name} (locked). Stand where people should press E for it.`)
	elseif action == "storage" or action == "garage" then
		local at, heading = here(staff)
		if action == "storage" then
			p.storage_at = { x = at.x, y = at.y, z = at.z }
			place(p, "hk_storage", "storage", p.name .. " · Storage", at, heading, { prop = p.id })
		else
			p.garage = { x = at.x, y = at.y, z = at.z, heading = heading }
			place(p, "hk_garage", "garage", p.name .. " · Garage", at, heading, { prop = p.id })
		end
		save()
		return ctx.reply(action == "storage" and "Storage set here." or "Garage set here: cars come out where you stand, facing your way.")
	elseif action == "info" then
		return ctx.reply(`{p.id} {p.name}, {p.area}, {p.kind}: {money(p.price)} / rent {money(p.rent)}, {p.storage} kg, {#p.doors} doors, storage {p.storage_at and "set" or "not set"}, garage {p.garage and "set" or "not set"}, owner {tostring(p.ownerName or "none")}`)
	elseif action == "price" then
		local target = props[words[1] or ""]
		local price, rentNow = tonumber(words[2]), tonumber(words[3])
		if not target or not price or not rentNow then return ctx.reply("/property price <id> <price> <rent>") end
		target.price, target.rent = math.max(0, math.floor(price)), math.max(0, math.floor(rentNow))
		save()
		pushAll()
		return ctx.reply("Prices changed.")
	elseif action == "evict" then
		local target = props[words[1] or ""]
		if not target then return ctx.reply("/property evict <id>") end
		local name = target.ownerName
		release(target)
		pushAll()
		return ctx.reply(`{target.name} is free again (was {tostring(name)}).`)
	elseif action == "delete" then
		local target = props[words[1] or ""]
		if not target then return ctx.reply("/property delete <id>") end
		if not staff:confirm("Delete " .. target.name .. "?", "Its doors go back to the game and its places are removed.") then return end
		for _, d in target.doors do setDoors(d, nil) end
		for _, pid in target.places or {} do XEL.removePlace(pid) end
		props[target.id] = nil
		save()
		pushAll()
		return ctx.reply("Deleted.")
	end
	return ctx.reply(HELP)
end)

---------------------------------------------------------------------------
-- Third eye (FasterMP 197+): hold Left Alt, look at a door, the storage or the garage.
-- With HEADKNOCKA-TARGET running, each spot gets our own menu (several options, icons);
-- without it, FasterMP's own list (one option per action). Either way the XEL E prompts go.
-- Each target is shown only to whom it is for: the owner (Lock/Unlock, Lock all, Keys),
-- key holders (Lock/Unlock, Lock all), everyone else (View on a place for sale, Knock).
-- eyeSync diffs what each property should have against what is up, every 2 s and right
-- after any change, so no code path can leave it stale.
---------------------------------------------------------------------------

local eyeOf = {} -- property id -> key -> {id, sig}
local eyeMode = nil -- "hkt" (HEADKNOCKA-TARGET) or "native" (FasterMP's list)

local function hktRunning()
	local r, why = call("HEADKNOCKA-TARGET", "has", "HEADKNOCKA-HOUSING", "-")
	return r ~= nil or not (type(why) == "string" and why:find("is not running", 1, true))
end

local function sourceOf(cid)
	local o = cid and XEL.getPlayerByCitizenId(cid)
	return o and o.source or nil
end

local function holders(p)
	local out = {}
	for cid in p.keys or {} do
		local s = sourceOf(cid)
		if s then table.insert(out, s) end
	end
	table.sort(out)
	return out
end

local function accessSources(p)
	local out = holders(p)
	local o = sourceOf(p.owner)
	if o then table.insert(out, o) end
	table.sort(out)
	return out
end

local function everyoneBut(skip)
	local no, out = {}, {}
	for _, s in skip do no[s] = true end
	for _, pl in XEL.getPlayers() do
		if pl.source and not no[pl.source] then table.insert(out, pl.source) end
	end
	table.sort(out)
	return out
end

-- What each property should have in the eye right now: key -> {title, zone, distance, see, options, data}.
local function wanted(p)
	local out = {}
	if p.draft then return out end
	local zone = function(at, r) return { x = at.x, y = at.y, z = at.z, radius = r } end
	local owner = sourceOf(p.owner)
	local keyed = holders(p)
	local access = accessSources(p)
	local anyLocked = false
	for _, d in p.doors do if d.locked ~= false then anyLocked = true end end
	for _, d in p.doors do
		if type(d.x) == "number" then
			local title = d.label .. " · " .. p.name
			local z = zone(d, Config.EyeDoorRadius)
			if p.owner then
				local toggle = d.locked ~= false and { name = "toggle", label = "Unlock", icon = "unlock" } or { name = "toggle", label = "Lock", icon = "lock" }
				local all = anyLocked and { name = "unlock_all", label = "Unlock every door", icon = "door" } or { name = "lock_all", label = "Lock every door", icon = "door" }
				out["o:" .. d.id] = { title = title, zone = z, distance = Config.EyeDistance, see = owner and { owner } or {},
					options = #p.doors > 1 and { toggle, { name = "manage", label = "Manage property", icon = "house" }, all, { name = "keys", label = "Keys", icon = "key" } }
						or { toggle, { name = "manage", label = "Manage property", icon = "house" }, { name = "keys", label = "Keys", icon = "key" } },
					data = { prop = p.id, door = d.id } }
				local kopts = #p.doors > 1 and { toggle, all } or { toggle }
				if p.keyDecor then kopts = table.clone(kopts); table.insert(kopts, { name = "manage", label = "Decorate", icon = "house" }) end
				out["d:" .. d.id] = { title = title, zone = z, distance = Config.EyeDistance, see = keyed,
					options = kopts, data = { prop = p.id, door = d.id } }
				out["k:" .. d.id] = { title = title, zone = z, distance = Config.EyeDistance, see = everyoneBut(access),
					options = { { name = "knock", label = "Knock", icon = "knock" } }, data = { prop = p.id, door = d.id } }
			elseif (p.price or 0) > 0 or (p.rent or 0) > 0 then
				local opts = {}
				if (p.price or 0) > 0 then table.insert(opts, { name = "buy", label = "Buy · " .. money(p.price), icon = "house" }) end
				if (p.rent or 0) > 0 then table.insert(opts, { name = "rent", label = "Rent · " .. money(p.rent) .. " / " .. Config.RentDays .. " days", icon = "key" }) end
				out["v:" .. d.id] = { title = p.name .. " · " .. (p.area or ""), zone = z, distance = Config.EyeDistance, see = nil,
					options = opts, data = { prop = p.id, door = d.id } }
			end
		end
	end
	if p.owner and p.storage_at then
		out.storage = { title = "Storage · " .. (p.storage or 50) .. " kg", zone = zone(p.storage_at, Config.EyeDoorRadius), distance = Config.EyeDistance,
			see = access, options = { { name = "storage", label = "Open storage", icon = "box" } }, data = { prop = p.id } }
	end
	if p.owner and p.wardrobe_at then
		out.wardrobe = { title = "Wardrobe · " .. p.name, zone = zone(p.wardrobe_at, Config.EyeDoorRadius), distance = Config.EyeDistance,
			see = access, options = { { name = "wardrobe", label = "Open wardrobe", icon = "shirt" } }, data = { prop = p.id } }
	end
	-- lamps and light switches (manage.luau): on/off, colour, brightness for the owner and key holders
	if p.owner and type(HK) == "table" and type(HK.lampTargets) == "function" then
		local ok, lamps = pcall(HK.lampTargets, p)
		if ok and type(lamps) == "table" then
			for k, w in lamps do w.see = access; out[k] = w end
		end
	end
	if p.owner and p.garage then
		out.garage = { title = "Garage · " .. p.name, zone = zone(p.garage, 2), distance = 4, see = access,
			options = { { name = "garage", label = "Garage", icon = "garage" } }, data = { prop = p.id } }
	end
	return out
end

-- One text for everything about a target, to tell whether it changed.
local function sigOf(w)
	local parts = { w.title or "", w.zone.x, w.zone.y, w.zone.z, w.zone.radius, w.distance }
	for _, o in w.options do table.insert(parts, o.name .. "=" .. o.label) end
	table.insert(parts, w.see and table.concat(w.see, ",") or "*")
	return table.concat(parts, "|")
end

local eyeBudget = 0 -- changes this second (FasterMP allows 100 native actions a second per resource)
set_interval(1000, function() eyeBudget = 0 end)

local function upAction(p, key, w)
	if eyeMode == "hkt" then
		local ok, why = call("HEADKNOCKA-TARGET", "add", { resource = "HEADKNOCKA-HOUSING", id = p.id .. ":" .. key, kind = "zone",
			zone = w.zone, distance = w.distance, title = w.title, options = w.options, see = w.see, handler = "eyePick", data = w.data })
		if not ok then print("[HEADKNOCKA-HOUSING] third eye: " .. tostring(why)); return nil end
		return p.id .. ":" .. key
	end
	-- FasterMP's own list: one action per option, its words on the list.
	local ids = {}
	for _, o in w.options do
		local data = table.clone(w.data)
		data.option = o.name
		local id, why = target.add({ kind = "zone", zone = w.zone, label = o.label, distance = w.distance, can_see = w.see, data = data })
		if id then table.insert(ids, id) else print("[HEADKNOCKA-HOUSING] third eye: " .. tostring(why)) end
	end
	return ids
end

local function downAction(id)
	if type(id) == "string" then call("HEADKNOCKA-TARGET", "remove", "HEADKNOCKA-HOUSING", id)
	elseif type(id) == "table" then for _, n in id do pcall(target.remove, n) end end
end

local function eyeSync(p)
	if not EYE or not eyeMode then return end
	local have = eyeOf[p.id] or {}
	eyeOf[p.id] = have
	local want = props[p.id] and wanted(p) or {}
	for key, a in have do
		if not want[key] then
			if eyeBudget >= 80 then return end
			eyeBudget += #(type(a.id) == "table" and a.id or { 1 })
			downAction(a.id)
			have[key] = nil
		end
	end
	for key, w in want do
		local sig = sigOf(w)
		local a = have[key]
		if not a or a.sig ~= sig then
			if eyeBudget >= 80 then return end
			if a and eyeMode == "native" then downAction(a.id) end -- ours replaces in place
			eyeBudget += eyeMode == "native" and (#w.options + 1) or 1
			local id = upAction(p, key, w)
			if id then have[key] = { id = id, sig = sig } else have[key] = nil end
		end
	end
end
eyeSyncRef = eyeSync

local function eyeSyncAll()
	if not EYE then return end
	local mode = hktRunning() and "hkt" or "native"
	if mode ~= eyeMode then
		-- HEADKNOCKA-TARGET came or went: take down what the other way put up, then put it all up again.
		for _, have in eyeOf do for _, a in have do downAction(a.id) end end
		eyeOf = {}
		eyeMode = mode
		print("[HEADKNOCKA-HOUSING] third eye: " .. (mode == "hkt" and "HEADKNOCKA-TARGET menus" or "the built-in list"))
	end
	for id, have in eyeOf do
		if not props[id] then
			for _, a in have do downAction(a.id) end
			eyeOf[id] = nil
		end
	end
	for _, p in props do eyeSync(p) end
end

if EYE then
	-- The XEL E prompts go: the eye does their work now. (/property and /housingcreator keep
	-- writing the spots; Config.ThirdEye = false brings the prompts back at the next start.)
	for _, p in props do
		for role in p.slot or {} do dropPlace(p, role) end
	end
	save()
	-- Places from older versions that no property remembers any more still drew an E prompt:
	-- every XEL place of ours goes, whatever made it.
	set_timeout(3000, function()
		XEL.thread(function()
			local n = 0
			for _, kind in { "hk_door", "hk_storage", "hk_garage" } do
				local ok, list = pcall(XEL.getPlaces, kind)
				if ok and type(list) == "table" then
					for _, pl in list do
						if type(pl) == "table" and pl.id and pcall(XEL.removePlace, pl.id) then n += 1 end
					end
				end
			end
			if n > 0 then print(`[HEADKNOCKA-HOUSING] third eye: {n} old E prompt place(s) taken away`) end
		end)
	end)
	set_timeout(1500, eyeSyncAll)
	set_interval(2000, eyeSyncAll)
	XEL.on("playerLoaded", function() set_timeout(500, eyeSyncAll) end)
	XEL.on("playerUnloaded", function() set_timeout(500, eyeSyncAll) end)
	print("[HEADKNOCKA-HOUSING] third eye on: doors, storage and garages are on Alt.")
end

local function eyeDoor(player, p, d)
	if p.draft then return player:notify("Not on the market yet.", "inform") end
	if not p.owner then return forSaleMenu(player, p) end
	if not hasAccess(player, p) then return player:notify("Locked.", "inform") end
	d.locked = d.locked == false
	if d.locked then closeThenLock(d) else openDoors(d) end
	save()
	eyeSync(p)
	player:notify(`{d.label}: {d.locked and "locked" or "unlocked"}.`, "inform", 2500)
	push(player)
end

local knocked = {} -- door id -> last knock (os.time)
local function eyeKnock(player, p, d)
	local now = os.time()
	if (knocked[d.id] or 0) + 5 > now then return player:notify("You just knocked.", "inform", 2000) end
	knocked[d.id] = now
	local told = 0
	for _, src in accessSources(p) do
		local who = XEL.getPlayer(src)
		if who then
			who:notify(`Someone is knocking at the {d.label:lower()} of {p.name}.`, "inform", 6000)
			told += 1
		end
	end
	player:notify(told > 0 and "You knock on the door." or "You knock. Nobody seems to be home.", "inform", 3000)
end

-- One pick, from either eye: `option` as wanted() named it, `data` = {prop, door?}.
local function eyePicked(src, option, data)
	if type(data) ~= "table" or type(option) ~= "string" then return end
	local p = props[data.prop or ""]
	local player = XEL.getPlayer(src)
	if not p or not player then return end
	XEL.thread(function()
		local d = nil
		if data.door then
			for _, q in p.doors do if q.id == data.door then d = q break end end
		end
		if option == "toggle" and d then eyeDoor(player, p, d)
		elseif option == "lock_all" then setAll(player, p, true); eyeSync(p)
		elseif option == "unlock_all" then setAll(player, p, false); eyeSync(p)
		elseif option == "keys" then keysMenu(player, p); eyeSync(p)
		elseif option == "knock" and d then eyeKnock(player, p, d)
		elseif option == "buy" or option == "rent" then
			if p.owner then return player:notify("Somebody lives here.", "inform") end
			if option == "buy" then buy(player, p) else rent(player, p) end
			eyeSync(p)
		elseif option == "storage" then
			if not hasAccess(player, p) then return player:notify("Locked.", "inform") end
			player:openStash(stashId(p), { label = p.name, slots = Config.StorageSlots, maxWeight = math.floor((p.storage or 50) * 1000) })
		elseif option == "garage" then
			if not hasAccess(player, p) then return player:notify("Locked.", "inform") end
			garageMenu(player, p)
		elseif type(HK) == "table" and type(HK.onEye) == "function" then
			HK.onEye(player, p, option, data)
		end
	end)
end

-- HEADKNOCKA-SPAWN asks for a character's homes: {{label, x, y, z, h?}}, every house they own or rent,
-- then the ones they hold a key to. Where: the owner's "Wake up here" spot, else inside by the storage,
-- else the middle of the footprint at the front door's height, else the front door.
provide("homes", function(cid)
	if type(cid) ~= "string" then return {} end
	local mine, keyed = {}, {}
	for _, p in props do
		if p.owner and not p.draft and (p.owner == cid or (p.keys or {})[cid]) then
			local at = p.spawn_at or p.storage_at
			local d = p.doors[1]
			if not at and type(p.zone) == "table" and type(p.zone.points) == "table" and #p.zone.points >= 3 and d then
				local cx, cy = 0, 0
				for _, q in p.zone.points do cx += q.x; cy += q.y end
				at = { x = cx / #p.zone.points, y = cy / #p.zone.points, z = d.z }
			end
			at = at or d
			if at then
				local row = { label = p.nick or p.name, x = at.x, y = at.y, z = at.z, h = at.h,
					desc = p.owner == cid and (p.mode == "rent" and "Your place (renting)" or "Your place") or `Key from {p.ownerName or "the owner"}` }
				table.insert(p.owner == cid and mine or keyed, row)
			end
		end
	end
	table.sort(mine, function(a, b) return a.label < b.label end)
	table.sort(keyed, function(a, b) return a.label < b.label end)
	for _, r in keyed do table.insert(mine, r) end
	return mine
end)

if EYE then
	-- HEADKNOCKA-TARGET hands picks here (it checked distance and who may see it).
	provide("eyePick", function(src, pick)
		if type(pick) == "table" then eyePicked(src, pick.option, pick.data) end
	end)
	-- FasterMP's own list (when HEADKNOCKA-TARGET isn't running).
	on("target_selected", function(src, id, what, data)
		if type(data) == "table" then eyePicked(src, data.option, data) end
	end)
end

---------------------------------------------------------------------------
-- Staff: /housingcreator (the panel in html/, client.luau talks to it)
---------------------------------------------------------------------------

local canOpen = type(DoorApi.SetDoorOpen) == "function"
local KINDS = { House = true, Apartment = true, Business = true, Garage = true }

local function isStaff(pl)
	return pl ~= nil and pl:isAtLeast(Config.StaffGroup)
end

local function doorRules()
	local n = 0
	for _, q in props do
		for _, d in q.doors do n += #idsOf(d) end
	end
	return n
end

local function checklist(p)
	local doorsOk = #p.doors > 0
	return {
		details = (p.name or "") ~= "" and ((p.price or 0) > 0 or (p.rent or 0) > 0),
		doors = doorsOk,
		storage = p.storage_at ~= nil,
		garage = p.garage ~= nil,
	}
end

local function summary(p)
	local c = checklist(p)
	local steps = (c.details and 1 or 0) + (c.doors and 1 or 0) + (c.storage and 1 or 0) + (c.garage and 1 or 0)
	return { id = p.id, name = p.name, area = p.area, draft = p.draft == true, owner = p.ownerName, mode = p.mode, steps = steps }
end

local function detail(p)
	local doors = {}
	for _, d in p.doors do
		table.insert(doors, { id = d.id, ids = idsOf(d), label = d.label, x = d.x, y = d.y, z = d.z, locked = d.locked ~= false })
	end
	return {
		id = p.id, name = p.name, area = p.area, kind = p.kind, price = p.price or 0, rent = p.rent or 0, storage = p.storage or 50,
		doors = doors, storage_at = p.storage_at, garage = p.garage, draft = p.draft == true, zone = p.zone,
		owner = p.ownerName, mode = p.mode, paidUntil = p.paidUntil and when(p.paidUntil) or nil,
		check = checklist(p), rules = doorRules(),
	}
end

-- The list goes in pieces: a page message may be 32 KB at most.
local function sendList(src)
	local all = {}
	for _, p in props do table.insert(all, summary(p)) end
	table.sort(all, function(a, b) return a.name:lower() < b.name:lower() end)
	local n = math.max(1, math.ceil(#all / 60))
	for i = 1, n do
		local part = {}
		for j = (i - 1) * 60 + 1, math.min(#all, i * 60) do table.insert(part, all[j]) end
		net.emit(src, "hk_housing:cr_list", i, n, part)
	end
end

local function sendProp(src, p)
	net.emit(src, "hk_housing:cr_prop", p and detail(p) or false)
end

local function cleanText(v, max)
	if type(v) ~= "string" then return nil end
	v = v:gsub("[%c<>]", ""):gsub("^%s+", ""):gsub("%s+$", "")
	if v == "" then return nil end
	return v:sub(1, max)
end

local function cleanNumber(v, lo, hi)
	v = tonumber(v)
	if not v or v ~= v then return nil end
	return math.clamp(math.floor(v), lo, hi)
end

-- Fields from the page's Details step; nil and why when something is off.
local function readDetails(f)
	if type(f) ~= "table" then return nil, "Nothing sent." end
	local name = cleanText(f.name, 40)
	if not name then return nil, "Give it a name." end
	local kind = KINDS[f.kind] and f.kind or "House"
	local out = {
		name = name,
		area = cleanText(f.area, 30) or "",
		kind = kind,
		price = cleanNumber(f.price, 0, 100000000) or 0,
		rent = cleanNumber(f.rent, 0, 1000000) or 0,
		storage = cleanNumber(f.storage, 10, 2000) or 100,
	}
	return out
end

local function doorId(v)
	local id = type(v) == "string" and v:lower():gsub("^0x", "") or ""
	if #id ~= 16 or not id:match("^%x+$") then return nil end
	return id
end

local function findDoor(p, id)
	for i, d in p.doors do
		for _, one in idsOf(d) do
			if one == id then return d, i end
		end
	end
	return nil
end

local function busyDoor(id)
	for _, q in props do
		if findDoor(q, id) then return q end
	end
	return nil
end

local function relabel(p)
	-- Places carry the property's name: renaming means putting them up again.
	for _, d in p.doors do
		place(p, "hk_door", "d:" .. d.id, p.name .. " · " .. d.label, d, 0, { prop = p.id, door = d.id })
	end
	if p.storage_at then place(p, "hk_storage", "storage", p.name .. " · Storage", p.storage_at, 0, { prop = p.id }) end
	if p.garage then place(p, "hk_garage", "garage", p.name .. " · Garage", p.garage, p.garage.heading or 0, { prop = p.id }) end
end

local testing = {}

net.limit("hk_housing:cr", 40, 10000)
net.on("hk_housing:cr", function(src, what, id, a)
	local staff = XEL.getPlayer(src)
	if not isStaff(staff) or type(what) ~= "string" then return end
	XEL.thread(function()
		local p = type(id) == "string" and props[id] or nil
		local function done(text, kind)
			if text then staff:notify(text, kind or "success", 3500) end
			if p then sendProp(src, p) end
			sendList(src)
		end

		if what == "list" then
			sendList(src)
			if p then sendProp(src, p) end
			return
		elseif what == "get" then
			editing[src] = p and p.id or nil
			return sendProp(src, p)
		elseif what == "create" then
			local f, why = readDetails(a)
			if not f then return staff:notify(why, "error") end
			local newId = "p" .. nextId
			nextId += 1
			p = { id = newId, name = f.name, area = f.area, kind = f.kind, price = f.price, rent = f.rent, storage = f.storage,
				doors = {}, keys = {}, places = {}, slot = {}, gen = 1, draft = true }
			props[newId] = p
			editing[src] = newId
			save()
			return done(f.name .. " made. Next: its doors.")
		end

		if not p then return staff:notify("That property is gone.", "error") end
		editing[src] = p.id
		local at, heading = here(staff)

		if what == "details" then
			local f, why = readDetails(a)
			if not f then return staff:notify(why, "error") end
			local renamed = f.name ~= p.name
			for k, v in f do p[k] = v end
			if renamed then relabel(p) end
			save()
			pushAll()
			return done("Saved.")
		elseif what == "door_add" then
			-- a.ids: one door, or the leaves of a double door, all on this one E spot
			local list = type(a) == "table" and (type(a.ids) == "table" and a.ids or { a.id }) or {}
			local ids, seen = {}, {}
			for i = 1, math.min(#list, 4) do
				local one = doorId(list[i])
				if one and not seen[one] then
					seen[one] = true
					table.insert(ids, one)
				end
			end
			if #ids == 0 then return staff:notify("A door ID is 16 hex digits, as doorprobe shows it.", "error") end
			for _, one in ids do
				local other = busyDoor(one)
				if other then return staff:notify(one .. " is already part of " .. other.name .. ".", "error") end
			end
			if doorRules() + #ids > 256 then return staff:notify("The server holds 256 locked doors at most.", "error") end
			local did = ids[1]
			local label = cleanText(type(a) == "table" and a.label, 24) or (#p.doors == 0 and "Front door" or ("Door " .. (#p.doors + 1)))
			table.insert(p.doors, { id = did, ids = ids, label = label, x = at.x, y = at.y, z = at.z, locked = true })
			place(p, "hk_door", "d:" .. did, p.name .. " · " .. label, at, heading, { prop = p.id, door = did })
			applyDoors(p)
			save()
			pushAll()
			return done(label .. (#ids > 1 and (" (" .. #ids .. " doors)") or "") .. " added. Its E spot is where you stand.")
		elseif what == "door_move" or what == "door_label" or what == "door_remove" or what == "door_test" then
			local d, i = findDoor(p, type(a) == "table" and a.id or a)
			if not d then return staff:notify("No such door here.", "error") end
			if what == "door_move" then
				d.x, d.y, d.z = at.x, at.y, at.z
				place(p, "hk_door", "d:" .. d.id, p.name .. " · " .. d.label, at, heading, { prop = p.id, door = d.id })
				save()
				return done(d.label .. ": E spot moved to where you stand.")
			elseif what == "door_label" then
				d.label = cleanText(type(a) == "table" and a.label or nil, 24) or d.label
				place(p, "hk_door", "d:" .. d.id, p.name .. " · " .. d.label, d, 0, { prop = p.id, door = d.id })
				save()
				return done()
			elseif what == "door_remove" then
				setDoors(d, nil)
				dropPlace(p, "d:" .. d.id)
				table.remove(p.doors, i)
				save()
				pushAll()
				return done(d.label .. " removed; that door is the game's again.", "inform")
			else
				if not canOpen then return staff:notify("This server can't open doors from a script.", "error") end
				if testing[d.id] then return end
				testing[d.id] = true
				setDoors(d, false)
				for _, one in idsOf(d) do pcall(DoorApi.SetDoorOpen, one, 1) end
				staff:notify(d.label .. " swings open for 4 seconds.", "inform", 3000)
				set_timeout(4000, function()
					for _, one in idsOf(d) do pcall(DoorApi.SetDoorOpen, one, nil) end
					testing[d.id] = nil
					local q = props[p.id]
					if q then applyDoors(q) end
				end)
				return
			end
		elseif what == "storage" then
			p.storage_at = { x = at.x, y = at.y, z = at.z }
			place(p, "hk_storage", "storage", p.name .. " · Storage", at, heading, { prop = p.id })
			save()
			return done("Storage set where you stand.")
		elseif what == "garage" then
			p.garage = { x = at.x, y = at.y, z = at.z, heading = heading }
			place(p, "hk_garage", "garage", p.name .. " · Garage", at, heading, { prop = p.id })
			save()
			return done("Garage set: cars come out here, facing your way.")
		elseif what == "zone" then
			-- The footprint: corners clicked in the creator's freecam, a floor and a ceiling. nil clears it.
			if a == nil or a == false then
				p.zone = nil
				save()
				pushAll()
				return done("Footprint cleared: the 10 m circle is used again.", "inform")
			end
			if type(a) ~= "table" or type(a.points) ~= "table" then return staff:notify("No corners.", "error") end
			local pts, anchor = {}, p.doors[1] or p.storage_at or at
			for _, q in a.points do
				local x, y = tonumber(type(q) == "table" and q.x), tonumber(type(q) == "table" and q.y)
				if not (x and y) then return staff:notify("A corner is broken.", "error") end
				if math.abs(x - anchor.x) > 150 or math.abs(y - anchor.y) > 150 then return staff:notify("A corner is too far from the house.", "error") end
				table.insert(pts, { x = math.floor(x * 100) / 100, y = math.floor(y * 100) / 100 })
			end
			if #pts < 3 or #pts > 24 then return staff:notify("A footprint needs 3 to 24 corners.", "error") end
			local zmin, zmax = tonumber(a.zmin), tonumber(a.zmax)
			if not (zmin and zmax) or zmax <= zmin or zmax - zmin > 80 then return staff:notify("Floor and ceiling don't fit.", "error") end
			p.zone = { points = pts, zmin = zmin, zmax = zmax }
			save()
			pushAll()
			return done(`Footprint set: {#pts} corners.`)
		elseif what == "garage_clear" then
			p.garage = nil
			dropPlace(p, "garage")
			save()
			return done("Garage removed.", "inform")
		elseif what == "publish" then
			local c = checklist(p)
			if not (c.details and c.doors and c.storage) then return staff:notify("Finish the checklist first: price, a door and storage.", "error") end
			p.draft = nil
			save()
			pushAll()
			return done(p.name .. " is on the market.")
		elseif what == "unpublish" then
			if p.owner then return staff:notify("Somebody lives there. Evict first.", "error") end
			p.draft = true
			save()
			pushAll()
			return done(p.name .. " is off the market.", "inform")
		elseif what == "tp" then
			local to = p.doors[1] or p.storage_at or p.garage
			if not to then return staff:notify("Nothing to go to yet.", "error") end
			staff:teleport({ x = to.x, y = to.y, z = to.z })
			return
		elseif what == "evict" then
			if not p.owner then return staff:notify("Nobody lives there.", "inform") end
			local name = p.ownerName
			release(p)
			pushAll()
			return done(p.name .. " is free again (was " .. tostring(name) .. ").", "inform")
		elseif what == "delete" then
			for _, d in p.doors do setDoors(d, nil) end
			for _, pid in p.places or {} do pcall(XEL.removePlace, pid) end
			local name = p.name
			props[p.id] = nil
			editing[src] = nil
			save()
			pushAll()
			p = nil
			sendProp(src, nil)
			return done(name .. " deleted.", "inform")
		end
	end)
end)

XEL.registerCommand("housingcreator", {
	help = "Housing creator panel (staff): make and edit properties step by step",
	group = Config.StaffGroup,
}, function(ctx)
	if not ctx.player then return ctx.reply("/housingcreator is used in game.") end
	net.emit(ctx.source, "hk_housing:cr_open", editing[ctx.source])
end)

-- With the third eye off (Config.ThirdEye = false, or a build without target.add), any XEL place
-- the eye had taken down is put back, so the E prompts return.
if not EYE then
	for _, p in props do
		local missing = (p.storage_at and not (p.slot or {}).storage) or (p.garage and not (p.slot or {}).garage)
		for _, d in p.doors do
			if not (p.slot or {})["d:" .. d.id] then missing = true end
		end
		if missing then relabel(p) end
	end
	save()
end

-- What manage.luau (furniture, Manage property, maids, the interior cleaner) uses from here.
HK = {
	props = props, save = save, push = push, pushAll = pushAll, money = money, when = when,
	isOwner = isOwner, hasAccess = hasAccess, insideZone = insideZone, accessSources = accessSources,
	setAll = setAll, keysMenu = keysMenu, sell = sell, stashId = stashId,
	eyeSync = function(p) if eyeSyncRef then pcall(eyeSyncRef, p) end end,
	-- the maid's visit: every door open while she's in, then each back as its owner left it
	maidDoors = function(p, open)
		for _, d in p.doors or {} do
			if open then openDoors(d) elseif d.locked ~= false then closeThenLock(d) end
		end
	end,
}

on("resource_stopping", function()
	save()
end)
