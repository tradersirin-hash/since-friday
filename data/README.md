# Our own data set

The contest data says what is on the shelf, not where it lies or how much damp it can take. These three
small files add that, and a fourth one says what happened over the weekend. **They are invented for this project** and describe no real warehouse.

| File | Rows | What it holds |
|---|---|---|
| `zones.csv` | 5 | Storage zones. `outside_air` is `yes` where the air from the dock doors reaches the stock. |
| `care.csv` | 16 | The highest relative humidity each part tolerates for a day or more, and what happens above it. Plausible values for planning, not a food-safety source. |
| `putaway.csv` | 120 | The zone and bin of every lot in the contest data, by lot id. Made by `tools/make_putaway.py`, which gives the same file every time. |
| `dock-sheet.csv` | see file | The weekend guard's list of trucks that came on 12 and 13 December, with boxes received and expiry dates. Made by `tools/make_docksheet.py`. Not loaded during the installation: booking it in is part of Monday morning. |

`SinceFriday.Setup` loads the first three into `SinceFriday.Zone`, `SinceFriday.Care` and the `locationNumber`
of SCO's own `ProductInventory` records. Change a file, run `SinceFriday.Setup.LoadOwnData` again, and
the damp-air plan changes with it.

Licence: MIT, like the rest of the project.
