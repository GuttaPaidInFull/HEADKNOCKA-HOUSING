-- HEADKNOCKA-HOUSING (c) 2026 HEADKNOCKA Scripts (Gutta). Licensed under the HEADKNOCKA Scripts License: see LICENSE. Not to be shared or re-released.
-- HEADKNOCKA-HOUSING settings. Shared by the server and the client.
Config = {
	StaffGroup = "admin", -- XEL group (and up) that may use /property; admins.txt always may
	SellBack = 0.70, -- selling a property gives this share of its price back to the bank
	RentDays = 7, -- one rent payment covers this many days
	RentGrace = 3, -- days a rent may be overdue before the tenant loses the place
	MaxKeys = 6, -- keys an owner may hand out per property
	MaxCarKeys = 4, -- keys an owner may hand out per car (garage panel)
	MaxOwned = 3, -- properties one character may own or rent at once
	GarageSlots = 4, -- vehicles one property garage holds
	RecallFee = 250, -- bringing a car that is out back to its garage from the phone
	DeliveryFee = 100, -- a car parked in another garage, brought to this house's garage
	ReleaseGarage = "central", -- XEL garage that cars parked at a house go to when the house is sold, lost or evicted
	GarageRingSide = 3, -- metres: the garage's blue ring stands this far to the right of where the car comes out
	DoorRadius = 1.6, -- metres: how close to a door, storage or garage the E prompt shows
	StorageSlots = 40,

	-- Third eye (FasterMP build 197+): hold Left Alt and look at a door, the storage or the garage.
	-- On older builds, or with ThirdEye = false, the XEL E prompts are used (back at the next start).
	ThirdEye = true,
	EyeDoorRadius = 0.8, -- metres: size of the spot you look at for a door or the storage
	EyeDistance = 2.5, -- metres: how close you must stand to use it

	-- The game's own residents (people living in a house) are cleared from a place once a player owns it:
	-- inside its footprint when staff drew one in /housingcreator, otherwise within this many metres
	-- of its storage spot (or its front door when there is no storage).
	ResidentRadius = 10,
	-- Within this many metres of an owned place its residents are taken away every ResidentFastMs
	-- (the game keeps making new ones): fast enough that one is gone before it is seen.
	ResidentFastRange = 60,
	ResidentFastMs = 250,
	ResidentInsideRange = 30, -- metres: this close to an owned place, every frame
	-- The game's own parked cars and traffic go from owned places too (car.clear_street, each second while
	-- a player is within 150 m): inside its footprint (or ResidentRadius) plus CarClearExtra metres, and
	-- GarageClearRadius around where its garage's cars come out. Players' cars and cars a script or the
	-- server made (XEL vehicles) always stay. false turns it off.
	ClearCars = true,
	CarClearExtra = 1, -- metres past the footprint's walls for cars (the drive, the kerb right by it)
	GarageClearRadius = 4, -- metres around where the garage's cars come out
	-- A footprint is cleared as small circles, CoverRadius metres each, every CoverStep metres inside it:
	-- the street and pavement around the house stay as they are.
	CoverRadius = 3,
	CoverStep = 4,

	-- Manage property (manage.luau): furniture, maids, the interior cleaner.
	FurnitureMax = 60, -- pieces placed in one house
	FurnitureStock = 40, -- pieces kept in a house's furniture storage, not placed
	FurnitureSellBack = 0.5, -- a piece sold (or a house sold with its furniture) pays this share back
	FurnitureDistance = 80, -- metres: how far away placed furniture shows
	FurnitureStream = 45, -- metres from the storage spot / first door: a house's furniture is up only while someone is this close (inside or at the door), so only lived-in homes count against the 512-object limit
	FurnitureMode = "auto", -- "auto": each player's game places the furniture (no city-wide limit) when every game online has world.place (FasterMP 2026-12-21+), else server props; "server" or "client" to force one
	FurnitureRadius = 25, -- metres around the storage spot, for a house without a footprint
	DirtPerDay = 12, -- the house gets this many % less clean a day
	MaidOnce = 350, MaidDaily = 250, MaidLiveIn = 1400, -- a one-time clean; a daily visit; a week of live-in
	MaidSecondsPerStop = 25, -- how long she cleans each spot
	MaidArriveSeconds = 20, -- a one-time maid comes this long after you call her
	MaidModel = "", -- a ped model key (16 hex digits); empty: a housekeeper in uniform (s_f_x_aa_mansionstaffhousekeeper_00)
	MaidWalkUpSeconds = 15, -- she walks from the driveway to the door first
	MaidStops = 6, -- spots she cleans: placed furniture first, then the house's own furniture
	MaidScenarios = { "BAE80858" }, -- what she does at each spot, in turn (the game's scenarios by hash: BAE80858 wipes down; D12777CE / 359B2A4B sweep, 2BAB131E mops, listed for men only)
	CleanerMaxHides = 900, -- the game's own pieces one house may clear (a game keeps 1024 script hides in all)

	-- The server's clock is UTC. Dates on the phone are shown in Eastern time.
	TimeOffsetHours = -5,
	DateFormat = "%m/%d %I:%M %p",
}
