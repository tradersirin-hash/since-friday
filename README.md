# Since Friday

**TL;DR** Sam runs the CrunchCo warehouse and comes back on Monday morning. A dashboard says how things stand; Sam's first question is *what changed while I was away?* Since Friday answers that from InterSystems Supply Chain Orchestrator (SCO): 6 new problems, 3 that got worse, and 23 store orders that cannot be packed until the candy canes are found. Every line says what to do next.

```
git clone https://github.com/tradersirin-hash/since-friday.git
cd since-friday
docker compose up -d --build --wait
```

Then open **http://localhost:52773/sincefriday/**. No login, no API key, no shell script, the same three lines on Windows, macOS and Linux.

![Monday morning: what is new, what got worse, what to do](docs/img/monday.png)

**[Watch the demo on YouTube](https://youtu.be/n57MkDq3k4Y)** (2:43, captions, no sound)

**[Try it online](https://since-friday.developer.iris-cloud.app/sincefriday/)**: no login, shared by all visitors. It goes back to Friday 11 December 15 minutes after the last change.

Entry for the InterSystems Programming Contest "The Holiday Rush: Supply Chain".

- [Five minutes as Sam](#five-minutes-as-sam)
- [The four tasks](#the-four-tasks)
- [The lot API and the 21st day](#the-lot-api-and-the-21st-day)
- [Trucks that suppliers announce (OASIS UBL)](#trucks-that-suppliers-announce-oasis-ubl)
- [PDF from any IRIS BI dashboard](#pdf-from-any-iris-bi-dashboard)
- [Power BI: whom do I call first?](#power-bi-whom-do-i-call-first)
- [Install](#install)
- [Check our numbers](#check-our-numbers)
- [Bonus table](#bonus-table)
- [What is real and what is invented](#what-is-real-and-what-is-invented)

## Five minutes as Sam

The contest data stops on Friday 11 December 2026. The app starts there, at the end of Sam's working day.

1. **Friday, before going home.** 11 open problems. Three lots are on their *last day to ship*: whoever packs them today saves 3,457 units. Friday's forecast already shows damp air reaching the dock at 02:00 on Monday, so 17 lots should move before the weekend.
2. **Press "Monday 14 Dec".** SCO looks at its data again with the new date. It opens 6 issues, 3 known ones got worse, 8 are still open. 117 of the 140 orders due by today can be packed; 23 wait for one part, candy canes. 26 trucks were due while nobody was there to book them in.
3. **Open "Truck with 430 x Candy Canes is missing".** The truck was last seen 98 km away and was due on Sunday, so the advice is to look at the dock before calling anybody. One click books it in.
4. **Or press "Use the sample sheet".** The weekend guard's list books 20 trucks in at once. All 140 orders can be packed, and SCO closes 9 issues by itself.
5. **Press "Print".** The handover fits on one sheet of paper, with a box to tick for every open problem.

Moving the date is not a trick of the page: SCO's own issue engine opens, changes and closes real issues. *Rules → Start again from Friday 11 December* brings Friday back.

## The four tasks

| Task | What Sam gets | SCO features used |
|---|---|---|
| **1. Supplier on-time KPI** | On-time share per supplier, against two dates. Against the day suppliers *promised*, all six score between 55.6% and 67.0%, which tells nobody apart. Against the day CrunchCo *asked for*, four are at 89% or better and two are near 60%. | Analytics cube `SinceFridayTrucks`, Business KPIs `SinceFridaySupplierOnTime` and `SinceFridaySupplierOnPromise`, each by supplier and by week |
| **2. Next-expiring lot API** | `GET /sincefriday/api/v1/lots/next?item=PART004` returns the lot, its bin, the last day it may ship, and every lot it skipped with the reason | SCO inventory data, IRIS REST service |
| **3. Humidity alert** | One issue per damp period, raised days ahead from the forecast, with the lots that have to move | SCO production (service → transformation → process), custom SCO objects `HumidityReading` and `DampSpell`, issue KPI `SinceFridayDampSpell`, issue analysis |
| **4. Warehouse dashboard** | The page above, and the same numbers as a native IRIS BI dashboard | 5 cubes, 9 Business KPIs, dashboard `Since Friday/Warehouse` |

Three of the nine KPIs are *issue KPIs*: missing trucks that orders wait for, lots that become too old between two working days, and damp air. SCO raises and closes the issues; three analysis processes in the production write down the cause, the effect and the options.

![The native IRIS BI dashboard](docs/img/iris-bi.png)

The native dashboard is at `http://localhost:52773/csp/sc/_DeepSee.UserPortal.DashboardViewer.zen?DASHBOARD=Since%20Friday/Warehouse.dashboard`. It asks for an IRIS user: `superuser` with the password `SYS`, the default of the image.

### Why the humidity alert does not look at the outdoor humidity

Outdoor humidity passed 70% on all 27 days we recorded, so an alert on that number would be on every day and nobody would read it. Cold air also gets much drier when it is warmed to room temperature. We calculate the humidity *inside* from the outdoor dew point and the temperature near the dock, and alert when it stays above 65% for hours. That happens 7 times in the four weeks up to 14 December. The limit, the temperature and the number of hours are settings.

The weather comes from [Open-Meteo](https://open-meteo.com/). So that everything works without internet access and gives the same answer every time, a second container replays recorded answers of that service. *Rules → Weather → live* asks the real one.

On Friday the app uses the forecast **as it was issued on Friday**, not the weather that came later. A warning that only works afterwards is no warning.

## The lot API and the 21st day

```
curl "http://localhost:52773/sincefriday/api/v1/lots/next?item=PART004"
curl "http://localhost:52773/sincefriday/api/v1/lots/next?item=PART004&boundary=ship"
curl "http://localhost:52773/sincefriday/api/v1/lots/next?item=Gingerbread%20Cookies%20(10%20ct)&asOf=2026-12-14&minDays=14"
```

The task says: skip lots that expire *within the next 3 weeks*. Does a lot that expires **exactly 21 days** from today count? It matters: three lots in the data sit on that day. We read "within" as including the 21st day, so such a lot is skipped and a lot needs at least 22 days. If your stores read it the other way, pass `boundary=ship`, or change the rule for everything (KPIs, cubes, issues) under *Rules*.

| Days left | `boundary=skip` (default) | `boundary=ship` |
|---|---|---|
| expired, 0 to 20 | skipped | skipped |
| **21** | **skipped** | **ships** |
| 22 and more | ships | ships |

"Today" is the business date, 11 December 2026 at the start, as the organisers asked. `asOf` and `minDays` change it for one call. All 21 routes are described in [web/openapi.json](web/openapi.json).

## Trucks that suppliers announce (OASIS UBL)

**Nobody types the weekend trucks by hand, and the supplier gets the shortage in writing.** A supplier sends its packing list as an OASIS UBL 2.1 *DespatchAdvice*. Since Friday checks it, and SCO expects one more truck, with its lots and expiry dates. When Sam books the truck in, the supplier gets a UBL *ReceiptAdvice*: what came, what is short, what goes back and why.

![Booking in an announced truck: lots and dates are filled in, and an old lot goes back](docs/img/ubl.png)

1. Under *Trucks the suppliers announced* press *Use the sample*. North Pole Confections comes on Monday with 1,010 units. One lot is marked already: it expires 17 days after it arrives, too late for a store.
2. Press *Monday 14 Dec*, then *It is here: book it in*. Lots and dates are filled in. Change what is different and send the old lot back.
3. *Receipt for the supplier* downloads the ReceiptAdvice. The production has put the same document into the folder `ubl/out`.

It is an integration example to copy: both documents use the official namespaces and are checked against the [official OASIS schemas](ubl/xsd), and they run through SCO's own production, by REST or by a folder. Wrong documents are refused as a whole, with a list of what is wrong. The same document twice is still one truck. [ubl/README.md](ubl/README.md) has the samples, the mapping to SCO and the parts you can take into your own IRIS project.

## PDF from any IRIS BI dashboard

A warehouse runs on paper: nobody carries a laptop between the racks. So Sam prints the handover, ticks the boxes while walking, and hangs the supplier chart on the wall for the Monday meeting.

The print control of IRIS BI prints one widget at a time and needs Java on the server. Since Friday puts the widgets of a dashboard on one sheet or on several and prints that as a PDF. It does so for **every** IRIS BI dashboard in the namespace, not only its own. It reads the dashboards of IRIS BI themselves; it is not part of DeepSeeWeb and does not print from there. On the page it is behind the button *Print*; as an API:

```
GET /sincefriday/api/v1/dashboards
GET /sincefriday/api/v1/dashboards.pdf?name=Since Friday/Warehouse&layout=screen
GET /sincefriday/api/v1/dashboards.pdf?name=Since Friday/Warehouse&sheets=Suppliers,Week;Stock,Late&paper=letter
```

- `layout=screen` keeps the arrangement of the dashboard on one sheet; `layout=pages` gives every widget its own sheet with all its rows.
- `sheets=` puts the widgets you name together: commas within a sheet, semicolons between sheets.
- `paper` is `a4`, `a3` or `letter`.

It is one ObjectScript class and two Python files, without a browser, a print server or any extra package. From ObjectScript: `##class(SinceFriday.Sheet).Print(...)`. The handover uses the same code:

<img src="docs/img/handover-pdf.png" alt="The Monday handover as a PDF" width="520">

## Power BI: whom do I call first?

On Monday 82 trucks are overdue, and only 15 of them carry a part that store orders wait for. [powerbi/since-friday.pbix](powerbi/since-friday.pbix) tells Sam which call comes first, and why.

![The Power BI report: the first call, the overdue trucks and the orders behind them](docs/img/powerbi.png)

Sam picks a supplier, and everything follows: the first call, how often this supplier is on time (against the day we asked for and the day they promised), its overdue trucks in the order to ask for them, and the store orders stuck behind them. A click on a truck shows only the orders that wait for it. The second page, *Is it a habit?*, shows the on-time share week by week and lists every late delivery to bring up on the phone.

**Open it** with Power BI Desktop. The data of Monday 14 December is inside, so it works without a database.

**Refresh it** from your own container. This needs the 64-bit InterSystems IRIS ODBC driver from the [InterSystems download portal](https://downloads.intersystems.com/components).

1. Open the SQL port as well: `docker compose -f compose.yaml -f compose.powerbi.yaml up -d --build --wait`
2. A new container starts on Friday. Press *Monday 14 Dec* on the page to get the numbers you see here.
3. In Power BI press *Home → Refresh*. When it asks, take *Basic* with the user `superuser` and the password `SYS`.

The report shows the business date it holds at the top. The data comes through the connector *InterSystems Health Insight* from one SQL view, [Report](src/cls/SinceFriday/BI/Report.cls), which calls the same rules as the page. It is a single query because the Community Edition takes eight connections at a time; a refresh needs two or three of them. If it still says *License Violation*, close other SQL connections and refresh again. If port 1972 is taken, set `SF_SQL_PORT` and change *Port* under *Transform data → Edit parameters*. [powerbi/](powerbi/) also holds the report as text, a Power BI project (`since-friday.pbip`).

## Install

**You need** Docker with Compose v2, about 1.6 GB of download and 7 GB of disk space. The first start builds the image in two to five minutes; after that it starts in about 20 seconds.

**With Docker**, the three lines at the top are everything. `--wait` returns when the page is ready.

| You want | Do this |
|---|---|
| Another port | `SF_PORT=52774 docker compose up -d --build --wait` (PowerShell: `$env:SF_PORT=52774` first) |
| A login on the page and the API | the same with `SF_LOGIN=1`; user `superuser`, password `SYS` |
| To see what happens when the weather service fails | the same with `WEATHER_FAIL=1` |
| Start again from Friday | *Rules → Start again from Friday 11 December* on the page |
| Stop and remove | `docker compose down` |
| Put it online, with everything but the page closed | [docker/online/README.md](docker/online/README.md) |

The page opens without a login because the port is only reachable from your own computer. The code behind it runs with its own IRIS role, not with `%All`.

The base image is `containers.intersystems.com/intersystems/supplychainorchestrator-community:2026.1-1.7.3`, pinned to the digest `sha256:b3f81d4a530251b9ed937125599b5f9c1fbde8f9b965b1a9f2098ec1febf6197` (amd64 `sha256:6ff41ba17da6…`, arm64 `sha256:a350cc47ee26…`). The contest data is fetched during the build from the organisers' [contest template](https://github.com/isc-chlangle/sc-developer-contest-setup) at a fixed commit and checked against [SHA-256 sums](data/contest-dataset.sha256). It is not copied into this repository.

### With IPM

On an SCO that runs already. IPM itself does not install in the SCO namespace ([known problem](https://github.com/intersystems-community/sco-bug-reports/issues/33)), so install it in `%SYS` and map it there with `zpm "enable -map -ns SC"`. Then, in the namespace `SC`:

```
zpm "repo -r -n registry -reset-defaults"
zpm "install since-friday"
do $system.Status.DisplayError(##class(SinceFriday.Setup).Begin("/path/to/dataset/"))
```

The first line tells IPM where the community registry is; a newly installed IPM knows none. Skip it if `zpm "repo -list"` shows the registry already. The folder in the last line holds the CSV files of the contest template, as your server sees it. If the data is loaded completely, you do not need the last line.

It worked when the last line ends with `Since Friday is ready` after eight lines with `ok`, and `http://<your server>/sincefriday/` shows the page. From a clone, `zpm "load /path/to/since-friday"` does the same as the `install` line and needs no registry.

Installed this way, the page asks for an IRIS user and the weather comes live from Open-Meteo. To see the native dashboard, also switch on analytics for the web application `/csp/sc` ([why](https://github.com/intersystems-community/sco-bug-reports/issues/34)).

<details>
<summary>Something does not work?</summary>

- **`port is already allocated`**: another IRIS uses 52773. Take another port, see above.
- **IRIS does not start during the build**: the Community Edition runs on 20 CPU cores at most. Give Docker fewer under *Settings → Resources*.
- **`Could not fetch https://raw.githubusercontent.com/…`**: the build needs to reach `raw.githubusercontent.com`. Without that, put the 17 CSV files of the contest template in a folder `dataset/` next to the Dockerfile.
- **Anything else**: `docker compose logs sco`.

</details>

## Check our numbers

```
docker compose exec sco python3 -m unittest discover -s tests/system
```

This plays the whole story through the API and compares every number with a second calculation, [tests/system/csv_oracle.py](tests/system/csv_oracle.py), which reads nothing but the CSV files. It also sends right, wrong and hostile supplier documents. It sets the business date back to Friday first. The tests in `tests/unit` need no container, only Python: `python -m unittest discover -s tests/unit`. [GitHub Actions](.github/workflows/test.yml) runs both from a clean clone, with the three lines from the top of this page.

A few numbers to compare with other solutions, all for 11 December with the default rules:

| | |
|---|---|
| Delivered shipments | 1,667, of which 1,381 (82.8%) on or before the requested day and 994 (59.6%) on or before the committed day |
| Units that can no longer ship | 69,660 of 122,783 (56.7%) |
| Open orders past their committed ship date | 93 |
| Value of all order lines | $361,968.39 |

How it is built, which SCO problems we met and what we did about them: [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

## Bonus table

| Bonus Title | Proof | Added |
|---|---|---|
| Build Your Own Dataset | [data/](data/): storage zones, humidity limits of 16 parts, a bin for each of the 120 lots, and the weekend dock sheet with 20 trucks. All four are used: they decide which lots must move before damp air comes in, where the picker walks, and which orders can be packed on Monday | + |
| Business Intelligence Visualization | [powerbi/since-friday.pbix](powerbi/since-friday.pbix): Sam picks a supplier and sees whom to call first, [how to open and refresh it](#power-bi-whom-do-i-call-first) | + |
| Embedded Python | Eight methods in [src/cls](src/cls/SinceFriday) with `Language = python` (for example [Plan.cls](src/cls/SinceFriday/Plan.cls) and [Air.cls](src/cls/SinceFriday/Weather/Air.cls)) and the modules in [src/python](src/python): packing plan, humidity inside, dock sheet, PDF | + |
| Docker Container Usage | [Dockerfile](Dockerfile), [compose.yaml](compose.yaml), one command: [Install](#install) | + |
| IPM Package Deployment | [module.xml](module.xml), [how to install it and how to see that it worked](#with-ipm) | + |
| Online Demo | [https://since-friday.developer.iris-cloud.app/sincefriday/](https://since-friday.developer.iris-cloud.app/sincefriday/) on InterSystems Developer Cloud: the same image as the Docker install, no login, back to Friday 15 minutes after the last change. [How it runs and what is closed](docker/online/README.md) | + |
| Implement an InterSystems Community Idea | [DP-I-165, OASIS UBL integration example](https://ideas.intersystems.com/ideas/DP-I-165): [what it does for Sam](#trucks-that-suppliers-announce-oasis-ubl), [samples, mapping and how to copy it](ubl/README.md), [src/cls/SinceFriday/UBL](src/cls/SinceFriday/UBL) | + |
| Find a Bug in Supply Chain Orchestrator | Two reports with steps to reproduce: [an analysis call without a body answers HTTP 500](https://github.com/intersystems-community/sco-bug-reports/issues/83) and [a second request marks a finished analysis as failed](https://github.com/intersystems-community/sco-bug-reports/issues/84) | + |
| Complete the Survey | Completed on 16 December 2026, with the link to our Open Exchange page as the project | + |
| First Article on Developer Community | | |
| Second Article on Developer Community | | |
| Video | [Sam's Friday evening and Monday morning, 2:43, with captions and no sound](https://youtu.be/n57MkDq3k4Y) | + |

## What is real and what is invented

- The orders, shipments, lots and suppliers are the contest data, unchanged.
- **Zones, bins, humidity limits and the weekend dock sheet are invented by us**, because the contest data says what is on the shelf but not where, nor what it can stand. [data/README.md](data/README.md) lists every file. The humidity limits are plausible values for planning, not a food-safety source.
- The supplier's despatch advice in [ubl/samples](ubl/samples) is invented. The supplier, the purchase order and the items in it are contest data, and the schemas are the official ones.
- The recorded weather is real Open-Meteo data for the coordinates of CrunchCo's warehouse in the contest data. The temperature near the dock (13 °C) is an assumption.
- The packing plan is ours: earliest promised ship date first, oldest usable lot first, an order is ready only when all its parts are there. SCO has no such plan in the Community Edition.
- 16 of the 520 open orders have nothing left to pack; they only wait for somebody to close them. The page says so where it matters.

Licence: [MIT](LICENSE). Weather data by [Open-Meteo.com](https://open-meteo.com/), [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). UBL schemas © OASIS Open, [notice](ubl/xsd/NOTICE.txt). InterSystems, IRIS and Supply Chain Orchestrator are trademarks of InterSystems Corporation; this project is not an InterSystems product.
