# Changelog

## 1.8.5 (2026-12-28)
- Doors lock, unlock and swing on SinkSink servers too. Before, housing only knew FasterMP's name for the
  door functions, so on SinkSink every door stayed open.
- Messages say "this build" instead of naming one platform.
- 1.8.3 and 1.8.4 were never released to the public.

## 1.8.2 (2026-12-22)
- Properties and Garage also show on the free [HEADKNOCKA Phone Lite](https://github.com/GuttaPaidInFull/HEADKNOCKA-PHONE-LITE): housing uses whichever phone runs.

## 1.8.1 (2026-12-21)
- Garage screen in place of the plain list: spaces used, cars parked here, cars in your other garages
  (brought over for `DeliveryFee`), cars out on the road (parked back here for `RecallFee`), impounded cars.
- Car keys: up to `MaxCarKeys` per car, given to someone next to you and taken back from the garage screen.
- Spawn at home: `provide("homes")` for spawn selectors, every house you own, rent or hold a key to;
  a "Wake up here" spot in Manage property.
- Maid: walks up from the drive, the doors stand open while she's in, she cleans the house's own
  furniture as well as placed pieces (`MaidStops`), wipes down at each spot (`MaidScenarios`), in a
  housekeeper's uniform (`MaidModel`). Never hidden by the resident stop.
- Only the footprint is cleared: neighbours and traffic on the road and sidewalk stay
  (`CarClearExtra`, `GarageClearRadius`, `CoverRadius`, `CoverStep`). The game's parked cars around the
  house are cleared; yours and other players' never are.
- Third eye: the old E prompts at doors, storage and the garage are taken away.
- Clean up room: faster point and remove (Q / wheel for the next piece, F for every small piece
  there), the room list fits the page again, the list applies at once.
- Manage property: denser shop (sort, icons by piece, owned badges), Furniture tab with search,
  storage tiles and compact rows, a Maid status card.
- Fixed: picking up a piece in Decorate could stop Manage property working (`clearPreview`).

## 1.8.0 (2026-12-21): first public release
- Garage: a blue ring within 5 m, E to open. Cars parked in other garages can be brought over (`DeliveryFee`). The ring stands beside the spot where the car comes out, and anyone standing on that spot is refused, so the car never spawns on top of you.
- A sold, lost or evicted house sends the cars in its garage to `ReleaseGarage`.
- Furniture is only up while someone is in or at the house. The owner is told when the limit is reached. Uses `world.place` when every game online has it (`FurnitureMode`).
- Clean up room: point and remove, Tick all keeps the room's lamps, and a clear note on servers without the engine calls.
- Residents are hidden (`peds.hide_area`) and never your own player.

## 1.7.0
- Manage property: furniture shop, Decorate, lamps, maid service, Clean up room, rename, wardrobe.

## 1.6.0
- Third eye on doors, storage and garage.

## 1.1.0 – 1.5.0
- `/housingcreator`, double doors, the phone apps, typing fixes.

## 1.0.0
- Properties: buy, rent, doors, keys, storage, garage, `/property`.
