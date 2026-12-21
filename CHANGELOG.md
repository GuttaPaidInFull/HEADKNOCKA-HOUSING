# Changelog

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
