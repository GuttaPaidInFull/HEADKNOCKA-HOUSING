# HEADKNOCKA-HOUSING

Housing for **FasterMP** servers running the **XEL** framework, by **HEADKNOCKA Scripts** (Gutta).
It's made for Euphoric RP.

The game's own houses and buildings become properties players can own. There are no instances and
no teleports: people walk into the real place, through its real doors.

> **Free to use on your server. Not to be shared, resold or re-released, edited or not.** See [LICENSE](LICENSE).

## What's in it

**Owning a place**
- Buy or rent the game's own houses and apartments. Rent is paid weekly from the bank while the
  tenant plays.
- Real doors lock and unlock. Keys can be given to friends and taken back.
- Storage (an XEL stash per house) and a garage at every property.
- Garage: a blue ring shows within 5 m. Press E for the garage screen: park, take a car out, have a
  car brought over from another garage, or park one that's out back here, each for a fee.
- Car keys: give a key to someone next to you from the garage screen. They open your house garages
  and take that car out when it's parked there.
- Spawn at home: works with a spawn selector that asks for `homes` (HEADKNOCKA-SPAWN does). Every
  house you own, rent or hold a key to is listed; set the exact spot with "Wake up here".
- Third eye (hold Left Alt) on doors, storage, garage and lamps.
- Phone apps: Properties (your places, for sale, for rent, waypoint, lock all, keys, sell) and
  Garage (where every car is, bring one back), on the free
  [HEADKNOCKA Phone Lite](https://github.com/GuttaPaidInFull/HEADKNOCKA-PHONE-LITE) (or HEADKNOCKA-PHONES).

**Manage property** (Alt at your door, or `/decorate` inside)
- A furniture shop with 735 pieces in 9 rooms, with a close-up preview of every piece.
- Decorate mode: pick a piece up and put it down where you look, turn it, raise or lower it,
  fine-tune it, copy it, or send it to storage.
- Lamps that light the room: switch them on and off, pick from 10 colours and 3 brightness levels,
  and add wall switches.
- Maid service: one-time, daily or live-in. A housekeeper walks up the drive, comes in and wipes down
  the house's own furniture and the pieces you placed, spot by spot.
- Clean up room: clear the game's own furniture and clutter, all at once or piece by piece
  (point and remove), and bring any of it back.
- Rename the place, move the storage, set a wardrobe spot and a spawn spot, and let key holders decorate.

**For staff**
- `/housingcreator`: a 5-step panel to set up a property (details, doors, storage, garage, publish),
  with a walk mode and door tests.
- `/property` commands: add, door, storage, garage, list, select, info, price, evict, delete.

## Requirements
- FasterMP, build 197 or newer, with an empty-world server (the game's own door locks off).
- XEL 1.0 (`xel_core`, and `xel_clothing` for the wardrobe).
- Optional: [HEADKNOCKA-TARGET](https://github.com/GuttaPaidInFull/HEADKNOCKA-TARGET) for the full third-eye menus (titles, icons, merged options). Without it, FasterMP's own list is used, and housing switches between the two by itself when TARGET starts or stops.

## FasterMP features this script uses

Some parts need engine features that were added to FasterMP for this script. **All of them are merged into FasterMP's main branch**, so they arrive with the next FasterMP release. Until your server and players run that release, the script checks for each one and works without it.

| Feature | Needs | Pull request |
|---|---|---|
| Residents stay out of owned houses | `peds.hide_area`, `peds.clear_area`, `peds.hold_area` | [#1204](https://github.com/traidy2222/FasterMP/pull/1204) (merged) |
| Clean up room (clear the game's furniture) | `world.parts`, `world.hide`, `world.unhide` | [#1370](https://github.com/traidy2222/FasterMP/pull/1370) (merged) |
| Furniture with no city-wide limit | `world.place`, `world.remove` | [#1371](https://github.com/traidy2222/FasterMP/pull/1371) (merged) |
| Place furniture exactly where you look | `world.raycast` | [#1202](https://github.com/traidy2222/FasterMP/pull/1202) (merged) |
| Pick doors from a list in /housingcreator | `door.near` | [#1203](https://github.com/traidy2222/FasterMP/pull/1203) (open; without it, staff paste `doorprobe`'s line) |

On a FasterMP release from before these:
- The game's residents may still be in houses.
- Clean up room says it needs a newer FasterMP.
- Furniture uses server props, which allows about 8 fully furnished houses with someone in them at once. Past that, the owner is told their furniture is waiting.
- Decorate places pieces on the floor in front of you.

## Install
1. Put the `HEADKNOCKA-HOUSING` folder in your server's `resources` folder and start it after
   `xel_core`.
2. Check `config.luau`. The main settings:
   - `MaxOwned`, `SellBack`, `RentDays`, `RentGrace`;
   - `GarageSlots`, `DeliveryFee`, `ReleaseGarage`;
   - `FurnitureMax`, the maid prices;
   - `TimeOffsetHours` for the dates shown on the phone.
3. In game, as XEL admin: `/housingcreator`, then **+ New property**, and follow the steps.

Data is kept in the resource's `store.json`, which is made on first start. Back it up with your
server.

## Credits
HEADKNOCKA-HOUSING by **HEADKNOCKA Scripts (Gutta)**. If your server has a credits page or channel,
name it there (see LICENSE, section 3). Third-party parts are listed in [NOTICE.md](NOTICE.md).
