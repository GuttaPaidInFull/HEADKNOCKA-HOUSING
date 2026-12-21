# Third-party parts

These files are not covered by the HEADKNOCKA Scripts License. They keep their own licenses:

| File | What it is | License |
|---|---|---|
| `xel.luau` | XEL framework SDK, copied unchanged as XEL asks | LGPL-3.0-or-later (XEL framework) |
| `html/fonts/Manrope.woff2` | Manrope font | SIL Open Font License 1.1 |
| `html/fonts/Saira.woff2` | Saira font | SIL Open Font License 1.1 |
| Furniture and part names in `html/furniture.json` and `html/partnames.json` | Object names from Kerosene's `data/objects.txt` | MIT |

The model keys in those two files are computed from the names (the low 64 bits of
MurmurHash3_x64_128, seed 0). Prices, rooms, categories and everything else in them are
HEADKNOCKA's.
