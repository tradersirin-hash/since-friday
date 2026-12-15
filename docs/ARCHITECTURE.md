# Since Friday: architecture and build plan

**What changed in the warehouse while Sam was away.**

Sam runs the CrunchCo warehouse. The contest data stops on Friday 11 December 2026. Sam comes back on Monday 14 December. Since Friday compares those two moments and starts with the difference.

## 1. The idea

A dashboard says how things stand. On a Monday morning the first question is different: *what changed since I went home?* The supplied data already holds the answer, because time alone moves it:

| Between Friday and Monday | From the supplied data |
|---|---|
| Lots that could ship on Friday and cannot on Monday | 3 lots, 3,457 units |
| Trucks due on Saturday and Sunday, no receipt in SCO yet | 26 |
| Open store orders past their committed ship date | 93 on Friday, 141 on Monday |
| Open store orders due out by Monday that can be packed from stock | 117 of 140; the other 23 wait for candy canes |
| Candy canes on the 26 weekend trucks | 1,001 packs, enough for all 23 |
| All open store orders that can be packed from stock | 225 on Friday, 189 on Monday: 93 packs of gingerbread got too old over the weekend |
| Weather | Friday's forecast already showed damp air reaching the warehouse in the early hours of Monday |

So the app has two moments and one link between them:

- **Friday close** (as of 11 December): use these lots before you go home, move this stock, expect these trucks.
- **Monday open** (as of 14 December): what is new, what got worse, what cleared by itself, what is still open. The first line says where to walk first.

The business date is a setting. Moving it from Friday to Monday makes SCO open and close real issues, so the whole issue life cycle can be seen in a few minutes on fixed data.

## 2. The four contest tasks

| Task | What we build | SCO features |
|---|---|---|
| 1. Supplier on-time KPI | Cube `SFSupplyShipment`, KPIs `SFSupplierOnTime` (against the date we asked for) and `SFSupplierOnPromise` (against the date the supplier committed to), both by supplier | Analytics Cube, Business KPI |
| 2. Next-expiring lot API | `GET /sincefriday/api/v1/lots/next?item=PART004`, with `asOf`, `minDays` and `boundary`; the answer lists every skipped lot and why | IRIS REST, SCO inventory data |
| 3. Humidity alerts | Weather service, transformation and process in the SCO production; one `DampSpell` record per damp period; issue KPI `SFDampSpell`; analysis process with options | Data Integration, Business KPI, Issue Management, Issue Analysis |
| 4. One-screen dashboard | Native dashboard `Since Friday/Warehouse` and the Since Friday page, both reading the same KPIs | Analytics Cube, Business KPI, Dashboard |

### Decisions on definitions

- **Today** is 11 December 2026, as the organiser confirmed. `Monday open` uses 14 December.
- **The 21st day.** A lot that expires exactly 21 days from today counts as "within the next 3 weeks" and is skipped. `boundary=ship` gives the other reading. Three lots sit on that line (PART004, PART007, PART011).
- **On time** means delivered on or before the day, by calendar day in the warehouse. Only delivered shipments count; overdue trucks are listed separately.
- **Two clocks for suppliers.** Against the committed date every supplier scores between 55.6% and 67.0%, so that number does not tell them apart. Against the date CrunchCo asked for, four suppliers are at 89% or better and two are near 60% (Golden Oven Bakery 63.7%, Prairie Crunch Snacks 59.6%). We show both and lead with the second.
- **Damp.** Outdoor relative humidity reached 70% on all 27 days of our recording (20 November to 16 December 2026), and cold outdoor air is dry once it is warmed, so an alert on that number would fire every day. We use the outdoor dew point and the indoor temperature to work out the humidity inside, and alert on that.

## 3. Parts

```
 weather (container)            sco (container: SCO Community 2026.1-1.7.3)
 ┌───────────────────┐  HTTP   ┌────────────────────────────────────────────────┐
 │ recorded forecast │ ──────► │ production: service → transformation → process │
 │ or Open-Meteo     │         │        │                                       │
 └───────────────────┘         │        ▼                                       │
                               │ SC.Data objects + DampSpell, Zone, Checkpoint  │
                               │        │                                       │
                               │        ▼                                       │
                               │ cubes → Business KPIs → SCO issues → analysis  │
                               │        │                                       │
                               │        ▼                                       │
                               │ REST /sincefriday/api/v1 · page · PDF sheet    │
                               └────────────────────────────────────────────────┘
                                        ▲
                               webgateway (container) ── localhost:52773
```

- `SinceFriday.Clock`: the business date; every cube and query asks it, none reads the system clock.
- `SinceFriday.Checkpoint`: what was open at each close. The Monday page compares two checkpoints.
- `SinceFriday.Cube.*`, `kpi/*.json`: cubes and KPI definitions.
- `SinceFriday.Weather.*`: service, messages, transformation, process. The dew-point calculation is Embedded Python.
- `SinceFriday.Pack`: which orders can be packed from which lots, oldest usable lot first.
- `SinceFriday.Sheet`: turns any IRIS BI dashboard into a PDF; the Monday sheet is one layout (Ideas Portal DPI-I-282).
- `SinceFriday.API`: the REST service.
- `data/`: our own data set: storage zones, which zone each lot is in, and the highest humidity each product tolerates. All of it is invented and labelled as such.

## 4. What is different

We looked at the applications already registered. Many have a Monday page, a call list and a plan for short parts, and at least one compares a Friday pick plan with a Monday one. We spend our time on five points:

1. **The change since the last shift is the product, not one view among many.** New, worse, cleared, still open, taken from the life cycle of SCO's own issues and covering trucks, lots, orders and weather together.
2. **Friday matters too.** The cheapest fix for a lot that is too old on Monday is to ship it on Friday.
3. **The forecast is the one known at that moment.** On Friday the app uses the forecast as issued on Friday, not the weather that came later.
4. **Every number opens.** Definition, KPI name, the call that returns it, and the rows behind it.
5. **One command on Windows, macOS and Linux.** No shell script, no host Python, no sudo step. The data set is fetched from the contest template at a fixed commit and checked against its SHA-256.

## 5. Build order

1. Containers: data set loaded, passwords usable, analytics enabled, healthy from a clean clone.
2. Clock, cubes, KPIs; every KPI checked against an independent calculation from the CSV files.
3. Next-lot API with tests for day 0, 20, 21 and 22.
4. Weather service, damp spells, issue, analysis.
5. Issue KPIs for trucks and lots; checkpoints; Friday and Monday.
6. Page, native dashboard, PDF sheet.
7. IPM package, tests in CI, README with the bonus table, captioned screen recording.
8. Clean-clone run on Windows and on Linux.

## 6. Known traps in SCO 2026.1-1.7.3 and what we do

| Trap (number in `intersystems-community/sco-bug-reports`) | Our answer |
|---|---|
| Durable directory must belong to user 51773 on Linux (#1) | No bind mount; the data lives in the image |
| Shipped passwords are expired (#2) | The build step clears the expiry |
| Analytics is off for `/csp/sc` (#34) | The build step turns it on |
| Percentage KPIs are rounded up (#23) and fail with a zero denominator (#4) | We show the raw counts and divide ourselves |
| A record whose issue was closed never gets a second issue (#9) | One record per damp spell; a reset command for replays |
| A KPI description over 128 characters blocks issues (#15) | A test checks the length |
| An issue KPI on a cube without a listing stops the master task (#39) | Every cube has a listing |
| The data loader skips `BOM.csv` (#3) and drops two columns (#57) | The build step fixes the headers and loads the missing values |
