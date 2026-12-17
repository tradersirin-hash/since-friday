# How Since Friday is built

A dashboard says how things stand. On a Monday morning the first question is different: *what changed since I went home?* The contest data already holds the answer, because time alone moves it:

| Between Friday 11 and Monday 14 December | From the contest data |
|---|---|
| Lots that could ship on Friday and cannot on Monday | 3 lots, 3,457 units |
| Trucks due on Saturday and Sunday without a receipt | 26 |
| Open store orders past their committed ship date | 93, then 141 |
| Open store orders due by the end of the day that can be packed | 94 of 97, then 117 of 140 |
| All open store orders that can be packed | 225, then 189: 93 packs of gingerbread got too old |

So the app keeps two moments, the last close and now, and shows the difference. The business date is a setting. Moving it makes SCO open and close real issues, so the life of an issue can be seen in five minutes on data that stands still.

## The parts

```
 weather (container)          sco (container, SCO Community 2026.1-1.7.3)
┌────────────────────┐ HTTP  ┌─────────────────────────────────────────────────────┐
│ recorded answers   │ ────► │ production: service → transformation → process      │
│ of Open-Meteo      │       │                  │                                  │
└────────────────────┘       │                  ▼                                  │
  or api.open-meteo.com      │ SCO objects + HumidityReading, DampSpell            │
                             │                  │              ▲                   │
                             │                  ▼              │ what depends on   │
                             │ 5 cubes → 9 Business KPIs       │ the day: packing  │
                             │                  │              │ plan, effect of   │
                             │                  ▼              │ missing trucks    │
                             │ SCO issues → 3 analysis processes                   │
                             │                  │                                  │
                             │                  ▼                                  │
                             │ snapshot per day → handover → API, page, PDF        │
                             └─────────────────────────────────────────────────────┘
```

| Where | What |
|---|---|
| `SinceFriday.Clock` | The business date. Cubes and queries ask it; nothing reads the system clock to judge a truck, an order or a lot. |
| `SinceFriday.Rules` | The rules at their edges: may this lot ship, was this truck on time. Cubes, KPIs and the API call the same two methods, so they cannot disagree. |
| `SinceFriday.Cube.*` | Trucks, lots, orders, order lines, damp spells. Each has a listing. |
| `SinceFriday.Analytics` | Definitions of the nine Business KPIs, registered through SCO's KPI API. |
| `SinceFriday.Weather.*` | Service, messages, transformation and process in the SCO production. |
| `SC.Data.HumidityReading`, `SC.Data.DampSpell` | Custom SCO objects, so they have their own place in SCO's data API. |
| `SinceFriday.Plan` | Which orders can be packed from which lots. |
| `SinceFriday.Dock` | Books trucks in, one by one or from a dock sheet: the goods become lots, and what came is kept line by line. |
| `SinceFriday.UBL.*` | A supplier's DespatchAdvice becomes a truck in SCO, a booked truck becomes a ReceiptAdvice. Four more items in the production. See [ubl/README.md](../ubl/README.md). |
| `SinceFriday.Analysis.*` | Business processes SCO runs for each new issue: cause, effect, options. |
| `SinceFriday.Shift` | Opens a working day: rebuild what depends on the day, let SCO update its issues, keep a snapshot. |
| `SinceFriday.Handover` | Compares two snapshots: new, worse, still open, cleared, done. |
| `SinceFriday.Dashboards`, `SinceFriday.Sheet` | The native dashboard, and the PDF of any dashboard. |
| `SinceFriday.API`, `SinceFriday.Web` | REST service and page. |
| `SinceFriday.BI.*` | SQL views for the Power BI report, which reads only `Report`. State, on-time answer and whom to ask first come from the classes above, so the report cannot disagree with the page. |
| `src/python` | Embedded Python without extra packages: humidity inside, packing plan, dock sheet, PDF. Each file can be tested without IRIS. |

## Opening a working day

1. Set the business date and stop SCO's minute task for a moment, so nobody reads half of the work.
2. Ask the weather service for the forecast of that day, work out the humidity inside and group damp hours into spells.
3. Make the packing plan, then find which overdue trucks carry a part that orders wait for.
4. Bring the five cubes up to date.
5. Let SCO update the issues of the three issue KPIs. SCO opens new ones and closes those whose reason is gone.
6. The analysis processes fill in cause, effect and options.
7. Keep what is open and the six numbers as the snapshot of this day.

This takes a few seconds. Booking in a truck repeats steps 3 to 7.

## Decisions

**The 21st day.** "Within the next 3 weeks" includes the 21st day, so a lot needs at least 22 days. Three lots sit on that line (PART004, PART007, PART011). `boundary=ship` gives the other reading, for one call or for everything.

**On time** means delivered on or before the day, by calendar day. Only delivered shipments count; a truck that is overdue and has not arrived is an issue, not a percentage.

**Two dates for suppliers.** Against the committed date all suppliers score between 55.6% and 67.0%. Against the requested date two of them stand out (Prairie Crunch Snacks 59.6%, Golden Oven Bakery 63.7%; the others 89.5% or better). We lead with the second and show both.

**Humidity inside, not outside.** Outdoor humidity passed 70% on all 27 recorded days. The dew point and the temperature near the dock give the humidity the cartons feel, with the Magnus formula.

**The forecast as it was known.** On Friday the app uses Friday's forecast. The recordings hold the answers of 11 and 14 December; later days get the one of the 14th, and the page says so.

**One issue per spell, not per reading.** SCO never opens a second issue for a record whose issue was closed. A damp spell is a record of its own, so every spell gets its own issue, and a forecast that changes moves the same record.

**Old lots do not shout.** 59 lots were too old to ship long before Friday. They are in the stock figure. Only a lot that crosses the line after `watchFrom` raises an issue.

**A supplier's document uses the paths that are there.** It becomes an ordinary shipment in SCO, so cubes, issues and the packing plan need no second way. Booking in is the same method as on the page and in the dock sheet; the receipt is written from what that method keeps. The schema check, the mapping and the production item are separate classes, so each can be used alone.

**A mistake refuses the whole document.** Half a truck in SCO is worse than none. Only what Sam has to judge, an old lot or an unknown purchase order, comes in with a warning.

**Percentages from counts.** SCO rounds a percentage KPI up to a whole number. The page shows 82.8% from the two counts of the same cube and links to the KPI.

## What we ran into

SCO 2026.1-1.7.3 is new, and the community collects its problems in [sco-bug-reports](https://github.com/intersystems-community/sco-bug-reports/issues). These touched us:

| Problem | What we do |
|---|---|
| On Linux a mounted data folder must belong to user 51773 (#1) | No mounted folder; the data is in the image |
| The shipped passwords are expired (#2) | The build clears that |
| Analytics is off for `/csp/sc` (#34) | The build switches it on |
| The loader skips `BOM.csv` because of its header (#3) and drops two columns of the shipments (#57) | `SinceFriday.Setup` adds what is missing and counts all 17 tables afterwards |
| Percentage KPIs are rounded up (#23) and fail when nothing matches (#4) | See above |
| A record gets one issue in its life (#9) | One record per damp spell; *Start again* deletes our issues |
| A KPI with a description over 128 characters raises no issues (#15) | A test checks the length |
| An issue KPI on a cube without a listing stops SCO's minute task (#39) | A test checks every cube |
| A KPI value read while its cube is being built is wrong or fails (#20) | The minute task waits while a day opens |
| A second request for the same analysis marks it as failed, even when it is finished (#84) | One request per analysis, the next one only after the last was taken; a failed analysis runs again |

## Tests

- `tests/unit` (no container): humidity formula, spells, packing plan, dock sheet, PDF writer, API description against the routes, limits of SCO, checksums of the UBL schemas.
- `tests/cls`: the rules at days 0, 20, 21 and 22 inside IRIS, working days, whether the web applications really ask for a login when told to, whether every issue gets its advice, also after SCO broke an analysis, and whether the SQL view of the Power BI report agrees with the page.
- `tests/system`: the story from Friday to Monday through the API, compared with a second calculation that reads only the CSV files. Then the supplier's documents: the sample, about forty wrong or hostile ones, both ways in, and the receipt compared with the sample file.

## Limits

- The contest data holds one warehouse. The setting `location` takes another one, but nobody has tried it on real data.
- Booking in a truck trusts the number Sam types. There is no check against the purchase order beyond the quantity on the shipment.
- A despatch advice in cases or pallets is refused, because the data has no pack sizes. More under [Limits](../ubl/README.md#limits).
- The page has no users of its own. With `SF_LOGIN=1` everybody with an IRIS account and the password gets the same view.
