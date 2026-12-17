import { h, bars, parts, humidity } from "./charts.js";

const API = "api/v1/";
const $ = (id) => document.getElementById(id);
const whole = new Intl.NumberFormat("en-US", { maximumFractionDigits: 0 });
const money = new Intl.NumberFormat("en-US", { style: "currency", currency: "USD", maximumFractionDigits: 0 });
const put = (node, ...children) => node.replaceChildren(...children.flat().filter(Boolean));
const plural = (count, one, many = `${one}s`) => `${whole.format(count)} ${count === 1 ? one : many}`;

let page = null;

// ---------------------------------------------------------------- talking to the API

async function call(path, options = {}) {
  let response;
  try {
    response = await fetch(API + path, options);
  } catch {
    throw new Error("The warehouse server does not answer. Is the container still running?");
  }
  const body = await response.json().catch(() => ({}));
  if (!response.ok) throw new Error(body.message || `The server answered ${response.status}.`);
  return body;
}

const post = (path, body, method = "POST") =>
  call(path, { method, headers: { "Content-Type": "application/json" }, body: JSON.stringify(body) });

/** Run something that changes data, show what is going on, then read the page again. */
async function change(text, work) {
  $("busy-text").textContent = text;
  $("busy").hidden = false;
  $("problem").hidden = true;
  try {
    const result = await work();
    await load();
    return result;
  } catch (error) {
    complain(error);
    return null;
  } finally {
    $("busy").hidden = true;
  }
}

function complain(error) {
  $("problem").textContent = error.message;
  $("problem").hidden = false;
  if ($("dialog").open) $("dialog").close();
  $("problem").scrollIntoView({ block: "nearest" });
}

// ---------------------------------------------------------------- the sentence at the top

function subline() {
  const { trucks, next, previous, weather } = page;
  const said = [];
  if (trucks.dueOnDaysOff) said.push(`${plural(trucks.dueOnDaysOff, "truck")} come in before ${next.name}, while nobody is here to write it down.`);
  if (previous && trucks.dueWhileAway) said.push(`${plural(trucks.dueWhileAway, "truck")} due while you were away ${trucks.dueWhileAway === 1 ? "has" : "have"} no receipt in SCO.`);
  const spell = weather.spells[0];
  // Sam comes in at six.
  if (spell) said.push(`Damp air ${spell.start > `${page.day.date} 06:00` ? "comes in" : "inside since"} ${moment(spell.start)}.`);
  return said.join(" ");
}

const moment = (text) => new Date(text.replace(" ", "T")).toLocaleDateString("en-GB", { weekday: "long" }) + ` at ${text.slice(11, 16)}`;
const shortDay = (text) => new Date(`${text}T12:00:00`).toLocaleDateString("en-GB", { day: "numeric", month: "short" });

// ---------------------------------------------------------------- numbers

/** name, value, unit behind it, what it was, whether more is worse, and the story behind the number */
function numberList() {
  const now = page.numbers, then = page.before || null, from = page.previous?.name;
  const was = (get, format, moreIsWorse) => {
    if (!then) return ["", ""];
    const old = get(then), current = get(now);
    if (old === undefined || old === null) return ["", ""];
    if (old === current) return [`same as on ${from}`, ""];
    return [`${format(old)} on ${from}`, (current > old) === moreIsWorse ? "bad" : "good"];
  };
  const percent = (value) => `${value}%`;
  return [
    { name: "Due by today, ready to pack", value: whole.format(now.dueNow.part), unit: `of ${now.dueNow.whole}`,
      was: was((n) => n.dueNow.whole - n.dueNow.part, (v) => `${v} could not be packed`, true),
      about: "Open store orders whose committed ship date is today or earlier, and how many of them can be packed completely from lots that may still ship. Orders get stock in the order of their ship date; each takes the lot that expires first.",
      kpi: "SinceFridayOrdersWaiting", link: `orders?state=ready&due=${page.day.date}` },
    { name: "Late store orders", value: whole.format(now.lateOrders.value), unit: "",
      was: was((n) => n.lateOrders.value, whole.format, true),
      about: `Open store orders whose committed ship date is before today.${now.lateOrders.nothingToPack ? ` Everything on ${now.lateOrders.nothingToPack} of them has been shipped; they only wait for somebody to close them in SCO.` : ""}`, kpi: "SinceFridayLateOrders", link: `orders?due=${page.day.date}&limit=500` },
    { name: "Open orders waiting for a part", value: whole.format(now.waitingOrders.value), unit: `of ${now.packable.whole}`,
      was: was((n) => n.waitingOrders.value, whole.format, true),
      about: "All open store orders, due or not, that cannot be packed completely today.", kpi: "SinceFridayOrdersWaiting", link: "orders?state=waiting" },
    { name: "Stock that cannot ship", value: percent(now.unshippable.value), unit: "of units",
      was: was((n) => n.unshippable.value, percent, true),
      about: `Units in lots that are expired or too close to their expiry date, out of all ${whole.format(now.unshippable.whole)} units on the shelf. ${ruleText()}`,
      kpi: "SinceFridayUnshippableStock" },
    { name: "Suppliers on time", value: percent(now.onTime.value), unit: "",
      was: [`${now.onPromise.value}% against their own promise`, ""],
      about: `Delivered trucks that arrived on or before the day we asked for: ${whole.format(now.onTime.part)} of ${whole.format(now.onTime.whole)}. Measured against the day the supplier committed to, it is ${whole.format(now.onPromise.part)}. Trucks that are still missing are not in this number; they are in the list on the left.`,
      kpi: "SinceFridaySupplierOnTime", link: "suppliers" },
    { name: "Revenue in the data", value: money.format(now.revenue.value), unit: "", was: ["20 Nov to 31 Jan", ""],
      about: "Value of all sales order lines in the data set, shipped or not.", kpi: "SinceFridayRevenue" },
  ];
}

const ruleText = () => `A lot ships when it has ${page.rule.boundary === "ship" ? `${page.rule.minDays} days or more` : `more than ${page.rule.minDays} days`} left.`;

function renderNumbers() {
  put($("numbers"), ...numberList().map((item) => h("button", { type: "button", class: "number", "aria-haspopup": "dialog", onclick: () => explain(item) },
    h("span", { class: "name" }, item.name),
    h("span", { class: "value" }, item.value, item.unit ? h("small", {}, ` ${item.unit}`) : null),
    h("span", { class: `was ${item.was[1]}` }, item.was[0]))));
}

function explain(item) {
  openDialog(item.name,
    h("p", {}, item.about),
    h("p", {}, "SCO Business KPI: ", h("code", {}, item.kpi)),
    h("p", {}, "Ask SCO itself: ", h("code", {}, `GET /api/SC/scbi/v1/kpi/values/${item.kpi}`)),
    item.link ? h("p", {}, h("a", { href: API + item.link, target: "_blank", rel: "noopener" }, "See the records behind it")) : null);
}

// ---------------------------------------------------------------- what changed

const GROUPS = [["new", "New"], ["worse", "Worse"], ["open", "Still open"], ["cleared", "Cleared by itself"], ["done", "Done by you"]];

function renderChanges() {
  const { changes, previous } = page;
  $("changes-title").textContent = previous ? `What changed since ${previous.name}` : "What cannot wait";
  const groups = GROUPS.filter(([key]) => changes[key].length).map(([key, title]) =>
    h("div", { class: "group" },
      h("h3", {}, h("span", { class: `mark ${key}` }), `${title} (${changes[key].length})`),
      changes[key].map((issue) => issueRow(issue, key))));
  if (!groups.length) groups.push(h("p", { class: "note" }, "No open problems."));
  put($("changes"), ...groups);
}

function issueRow(issue, group) {
  const closed = group === "cleared" || group === "done";
  const { analysis } = issue;
  const todo = closed ? "" : analysis.status === "completed" ? analysis.recommendation : analysis.status === "failed" ? "No advice" : "Working out advice";
  return h("details", { class: "issue" },
    h("summary", {},
      h("span", { class: "title" }, issue.title),
      h("span", { class: "todo" }, todo),
      h("span", { class: "detail" }, issue.detail, issue.why ? h("span", { class: "why" }, issue.why) : null, issue.note ? h("span", { class: "why" }, `Note: ${issue.note}`) : null)),
    h("div", { class: "more" },
      analysis.cause ? h("p", {}, analysis.cause) : null,
      analysis.impact ? h("p", {}, analysis.impact) : null,
      issue.facts.lots?.length ? lotsInTheWay(issue.facts.lots) : null,
      analysis.options.length && !closed ? h("ol", { class: "options" }, analysis.options.map((option) =>
        h("li", { class: option.recommended ? "first" : "" }, h("b", {}, option.name), option.description,
          option.cost ? h("span", { class: "cost" }, ` At stake: ${money.format(option.cost)}.`) : null))) : null,
      closed ? null : h("div", { class: "actions" },
        issue.bookable ? h("button", { type: "button", onclick: () => bookIn(issue.facts) }, "It is here: book it in") : null,
        issue.type === "SupplyShipment" ? h("button", { type: "button", class: "quiet", onclick: (event) => copyQuestion(event, issue) }, "Copy a message to the carrier") : null,
        h("button", { type: "button", class: "quiet", onclick: () => closeIssue(issue) }, "Close with a note")),
      h("p", { class: "trace" }, `SCO issue ${issue.uid} from Business KPI ${issue.kpi}, about ${issue.type} ${issue.facts.uid}`)));
}

function lotsInTheWay(lots) {
  return h("details", { class: "plain" }, h("summary", {}, `See the ${plural(lots.length, "lot")} in the damp air`),
    h("table", {}, h("thead", {}, h("tr", {}, ["Bin", "Item", "What happens"].map((title) => h("th", {}, title)), h("th", { class: "n" }, "Units"))),
      h("tbody", {}, lots.map((lot) => h("tr", {}, h("td", {}, lot.bin), h("td", {}, lot.name), h("td", {}, `${lot.effect} above ${lot.tolerates}%`), h("td", { class: "n" }, whole.format(lot.quantity)))))));
}

async function copyQuestion(event, issue) {
  const { facts } = issue, button = event.currentTarget;
  const load = facts.load.map((line) => `${line.quantity} x ${line.name}`).join(", ");
  const text = `Hello ${facts.carrier}, shipment ${facts.uid} from ${facts.supplier} was due at ${page.warehouse} on ${facts.dueName}. We have no receipt. Load: ${load}. Where is the truck now, and when does it arrive?`;
  try {
    await navigator.clipboard.writeText(text);
    button.textContent = "Copied";
    setTimeout(() => { button.textContent = "Copy a message to the carrier"; }, 2000);
  } catch {
    openDialog("Message to the carrier", h("textarea", { rows: 6, readonly: true }, text));
  }
}

function closeIssue(issue) {
  const note = h("textarea", { id: "note", rows: 3, maxlength: 500, required: true });
  openDialog("Close with a note", h("form", { onsubmit: (event) => {
    event.preventDefault();
    $("dialog").close();
    change("Closing the issue in SCO", () => post(`issues/${encodeURIComponent(issue.uid)}/close`, { note: note.value }));
  } }, h("p", {}, issue.title), h("label", { for: "note" }, "What did you do? The note stays with the issue in SCO."), note, h("p", { class: "actions", style: "margin-top:12px" }, h("button", {}, "Close the issue"))));
  note.focus();
}

const daysLeft = (expires, day) => Math.round((Date.parse(expires) - Date.parse(day)) / 86400000);

/** Why a lot that comes in on this day cannot go to a store, or "". The same rule as on the server. */
function tooLate(expires, day) {
  const left = daysLeft(expires, day), { minDays, boundary } = page.rule;
  if (!expires || (boundary === "ship" ? left >= minDays : left > minDays)) return "";
  return `expires ${shortDay(expires)}, ${left < 0 ? "before it arrived" : `${plural(left, "day")} after it arrived`}: too late for a store`;
}

function bookIn(facts) {
  const announced = facts.load.some((line) => line.lotNumber || line.expires);
  const arrived = h("input", { id: "arrived", type: "datetime-local", required: true, value: `${page.day.date}T06:30`, max: `${page.day.date}T23:59` });
  const why = h("input", { id: "why", maxlength: 500 });
  const reason = h("div", { hidden: true }, h("label", { for: "why" }, "Why does it go back? The supplier reads this on the receipt."), why);
  const lines = facts.load.map((line, index) => {
    const received = h("input", { id: `q${index}`, type: "number", min: 0, step: 1, required: true, value: line.quantity });
    const rejected = h("input", { id: `r${index}`, type: "number", min: 0, step: 1, required: true, value: 0 });
    const expires = h("input", { id: `e${index}`, type: "date", value: line.expires ?? "" });
    const note = h("p", { class: "note" });
    return { line, index, received, rejected, expires, note };
  });
  const check = () => {
    const day = arrived.value.slice(0, 10), back = lines.filter((row) => Number(row.rejected.value) > 0);
    for (const row of lines) {
      row.rejected.max = row.received.value;
      const late = tooLate(row.expires.value, day);
      row.note.textContent = late && `This lot ${late}.`;
      row.note.hidden = !late;
    }
    reason.hidden = !back.length;
    why.required = back.length > 0;
    const [first] = back.map((row) => tooLate(row.expires.value, day)).filter(Boolean);
    if (back.length && !why.value && first) why.value = first[0].toUpperCase() + first.slice(1);
  };
  openDialog("Book the truck in", h("form", { style: "display:grid;gap:14px", oninput: (event) => { if (event.target !== why) check(); }, onsubmit: (event) => {
    event.preventDefault();
    $("dialog").close();
    change("Booking in, then working out which orders this frees", () => post(`trucks/${encodeURIComponent(facts.uid)}/receipt`, {
      arrived: `${arrived.value.replace("T", " ")}:00`,
      lines: lines.map(({ line, received, rejected, expires }) => ({ line: line.line, part: line.part, received: Number(received.value), rejected: Number(rejected.value),
        reason: Number(rejected.value) ? why.value : "", expires: expires.value })),
    }));
  } }, h("p", {}, `${facts.supplier}${facts.carrier ? ` with ${facts.carrier}` : ""}, due ${facts.dueName}. ${announced ? "Units, lots and dates are what the supplier sent. Change what is different." : "Leave the expiry date empty when the label is not at hand; the lot is then picked last."}`),
  h("div", {}, h("label", { for: "arrived" }, "Arrived"), arrived),
  lines.map((row) => h("div", { class: "line" }, h("span", {}, row.line.name, row.line.lotNumber ? h("span", { class: "lot" }, `Lot ${row.line.lotNumber}`) : null),
    h("div", {}, h("label", { for: row.received.id }, "Came"), row.received), h("div", {}, h("label", { for: row.rejected.id }, "Goes back"), row.rejected),
    h("div", {}, h("label", { for: row.expires.id }, "Expires"), row.expires), row.note)),
  reason,
  h("p", {}, h("button", {}, "Book it in"))));
  check();
}

// ---------------------------------------------------------------- trucks the suppliers announced

function renderAnnounced() {
  const file = h("input", { type: "file", id: "advice-file", accept: ".xml,application/xml,text/xml", onchange: () => { if (file.files[0]) announce(file.files[0]); } });
  put($("announced"),
    page.announced.map(announcedRow),
    page.announced.length ? null : h("p", {}, "A supplier can send its packing list ahead. The truck is then expected here with its lots and dates, and nobody has to type it in."),
    h("div", { class: "actions" }, file, h("label", { for: "advice-file", class: "button quiet" }, "Choose a despatch advice"),
      page.announced.length ? null : h("button", { type: "button", class: "quiet", onclick: async () => announce(await (await fetch(`${API}despatch-advices/sample`)).blob()) }, "Use the sample")));
}

function announcedRow({ units, facts, warnings, receipt }) {
  const [first, ...rest] = facts.load, came = [];
  if (receipt) {
    came.push(`${whole.format(receipt.received)} came`);
    if (receipt.short) came.push(`${whole.format(receipt.short)} short`);
    if (receipt.over) came.push(`${whole.format(receipt.over)} too many`);
    if (receipt.rejected) came.push(`${whole.format(receipt.rejected)} go back`);
  }
  return h("div", { class: "truck" },
    h("p", {}, h("b", {}, facts.supplier), h("span", { class: "when" }, receipt ? "Booked in" : facts.state === "Due today" ? "Due today" : `${facts.state === "Overdue" ? "Overdue since" : "Due"} ${facts.dueName}`)),
    h("p", { class: "note" }, receipt ? `${came.join(", ")}.` : `${plural(units, "unit")}: ${whole.format(first.quantity)} x ${first.name}${rest.length ? ` and ${plural(rest.length, "more line")}` : ""}`),
    receipt ? null : warnings.map((text) => h("p", { class: "note warn" }, `${text}.`)),
    h("p", { class: "actions" }, receipt ? h("a", { class: "button quiet", href: `${API}trucks/${encodeURIComponent(facts.uid)}/receipt`, download: "" }, "Receipt for the supplier")
      : h("button", { type: "button", onclick: () => bookIn(facts) }, "It is here: book it in")));
}

async function announce(file) {
  const result = await change("Reading the despatch advice", () => call("despatch-advices", { method: "POST", headers: { "Content-Type": "application/xml" }, body: file }));
  if (!result) return;
  const truck = page.announced.find((row) => row.facts.uid === result.truck);
  openDialog(result.again ? "Nothing new" : "The truck is expected",
    h("p", {}, result.again ? `Despatch advice ${result.document} came in before. There is still one truck for it.`
      : `${truck.facts.supplier} comes on ${truck.facts.dueName} with ${plural(truck.units, "unit")}. Lots and dates are filled in when you book it in.`),
    result.warnings.length ? h("ul", {}, result.warnings.map((text) => h("li", {}, `${text}.`))) : null);
}

// ---------------------------------------------------------------- dock sheet

function renderSheet() {
  const { trucks, previous } = page, box = $("sheet");
  box.hidden = !previous || !trucks.dueWhileAway || trucks.fromSheet > 0;
  if (box.hidden) return;
  const file = h("input", { type: "file", id: "sheet-file", accept: ".csv,text/csv", onchange: async () => { if (file.files[0]) send(await file.files[0].text()); } });
  put(box, 
    h("p", {}, h("b", {}, `Did the weekend guard keep a dock sheet?`), ` ${plural(trucks.dueWhileAway, "truck")} were due while you were away. Book them all in at once from a CSV file.`),
    file, h("label", { for: "sheet-file", class: "button quiet" }, "Choose a file"),
    h("button", { type: "button", onclick: async () => { const answer = await fetch(`${API}dock-sheet/sample`); send(await answer.text()); } }, "Use the sample sheet"));
  async function send(text) {
    const result = await change("Booking in the weekend trucks, then planning the orders again",
      () => call("dock-sheet", { method: "POST", headers: { "Content-Type": "text/csv" }, body: text }));
    if (result) openDialog("Dock sheet booked in",
      h("p", {}, `${plural(result.trucks, "truck")} with ${whole.format(result.units)} units are in SCO now.`),
      h("p", {}, `${page.numbers.dueNow.part} of ${page.numbers.dueNow.whole} orders due by today can be packed. SCO closed ${plural(page.changes.cleared.length, "issue")} by itself.`),
      page.trucks.dueWhileAway ? h("p", {}, `${plural(page.trucks.dueWhileAway, "truck")} due over the days off ${page.trucks.dueWhileAway === 1 ? "is" : "are"} not on the sheet.`) : null,
      result.errors.length ? h("ul", {}, result.errors.map((text) => h("li", {}, text))) : null);
  }
}

// ---------------------------------------------------------------- next lot

function renderItems() {
  const select = $("item"), chosen = select.value || "PART004";
  put(select, ...page.items.map((item) => h("option", { value: item.id }, item.name)));
  select.value = page.items.some((item) => item.id === chosen) ? chosen : page.items[0]?.id;
  findLot();
}

async function findLot() {
  try {
    const answer = await call(`lots/next?item=${encodeURIComponent($("item").value)}`);
    const { lot, skipped, after } = answer;
    put($("lot"), 
      lot ? h("div", { class: "pick" },
        h("span", { class: "bin" }, `Bin ${lot.bin || "not set"}`),
        h("span", {}, `${plural(lot.quantity, "unit")}, ${lot.expires ? `expires ${shortDay(lot.expires)} (${plural(lot.daysLeft, "day")} left)` : "no expiry date"}`),
        lot.lastShipDay ? h("span", { class: "note", style: "margin:0" }, `Last day it may ship: ${shortDay(lot.lastShipDay)}`) : null,
        h("code", {}, lot.id)) : h("div", { class: "pick" }, answer.message),
      skipped.length ? h("details", { class: "plain" }, h("summary", {}, `${plural(skipped.length, "lot")} skipped, and why`),
        h("table", {}, h("tbody", {}, skipped.map((row) => h("tr", {}, h("td", {}, row.bin), h("td", {}, row.reason), h("td", { class: "n" }, whole.format(row.quantity))))))) : null,
      h("p", { class: "note" }, `${answer.rule.replace(answer.asOf, shortDay(answer.asOf))} ${after.length ? `${plural(after.length, "more lot")} behind it.` : "Nothing behind it."}`));
  } catch (error) {
    put($("lot"), h("p", { class: "note" }, error.message));
  }
}

// ---------------------------------------------------------------- panels

function renderSuppliers() {
  put($("suppliers"), 
    h("table", { class: "fixed" }, h("thead", {}, h("tr", {}, h("th", { style: "width:34%" }, "Supplier"), h("th", {}, ""), h("th", { class: "n", style: "width:19%" }, "Day we asked for"), h("th", { class: "n", style: "width:19%" }, "Day they promised"))),
      h("tbody", {}, page.suppliers.map((row) => h("tr", {}, h("td", {}, row.name),
        h("td", {}, h("div", { class: "meter" }, h("div", { class: "bar", style: `width:${row.onTime.value}%` }), h("div", { class: "bar quiet", style: `width:${row.onPromise.value}%` }))),
        h("td", { class: "n" }, `${row.onTime.value.toFixed(1)}%`), h("td", { class: "n" }, `${row.onPromise.value.toFixed(1)}%`))))),
    h("p", { class: "note" }, `${whole.format(page.numbers.onTime.whole)} delivered trucks. The same truck can be early for one day and late for the other.`));
}

function renderAir() {
  const { weather } = page;
  if (!weather.hours.length) {
    put($("air"), h("p", {}, weather.error || weather.issued ? "No weather for this day." : "No weather yet."), h("p", { class: "note" }, weather.error || (weather.issued ? `The forecast of ${shortDay(weather.issued)} (${weather.source}) does not reach this day.` : "The weather service has not answered yet.")));
    return;
  }
  const spell = weather.spells[0];
  put($("air"), 
    h("p", { class: "legend" }, h("span", {}, h("i"), `Inside, at ${weather.indoorTemperature} °C`), h("span", {}, h("i", { class: "quiet" }), "Outside"), h("span", {}, `Dashed: limit, ${weather.limit}%`)),
    humidity(weather),
    h("p", {}, spell ? `Above the limit from ${moment(spell.start)} to ${moment(spell.end)}.` : "The stock stays dry in this forecast."),
    h("p", { class: "note" }, `Cold outdoor air dries when it warms up, so the inside value decides. Forecast of ${shortDay(weather.issued)}. ${weather.source}. Weather data by Open-Meteo.com (CC BY 4.0).`),
    weather.error ? h("p", { class: "note" }, `The last update failed, this is the forecast before it. ${weather.error}`) : null);
}

function renderStock() {
  const classes = { Good: "p-good", "Last day to ship": "p-last", "Too old to ship": "p-old", Expired: "p-gone" };
  const rows = Object.keys(classes).map((label) => ({ label, cls: classes[label], value: page.stock.find((row) => row.label === label)?.whole ?? 0 })).filter((row) => row.value);
  put($("stock"), parts(rows, whole.format), h("p", { class: "note" }, ruleText()));
}

function renderRevenue() {
  put($("revenue"), bars(page.revenue.map((row) => ({ label: row.label, value: row.value, text: money.format(row.value) }))));
}

// ---------------------------------------------------------------- dialogs

function openDialog(title, ...content) {
  $("dialog-title").textContent = title;
  put($("dialog-body"), ...content.filter(Boolean));
  if (!$("dialog").open) $("dialog").showModal();
}

const LABELS = { asOf: "Business date", watchFrom: "Watch lots from", minDays: "Days a lot must have left", boundary: "A lot with exactly that many days", horizonDays: "Days to look ahead", location: "Warehouse", weatherSource: "Weather", recordedUrl: "Recorded weather", liveUrl: "Live weather", dampLimit: "Humidity limit inside, %", dampHours: "Hours above the limit", indoorTemperature: "Temperature near the dock, °C" };
const CHOICES = { boundary: ["skip", "ship"], weatherSource: ["recorded", "live"] };

async function settings() {
  try {
    const list = await call("settings");
    openDialog("Rules", h("p", { class: "note" }, "A change is worked out again for the whole page. Nothing here is hidden in code."),
      ...list.filter((row) => !["asOf", "location", "recordedUrl", "liveUrl"].includes(row.name)).map((row) => {
        const field = CHOICES[row.name] ? h("select", { id: `set-${row.name}` }, CHOICES[row.name].map((value) => h("option", { value }, value))) : h("input", { id: `set-${row.name}` });
        field.value = row.value;
        return h("form", { class: "rule", onsubmit: (event) => {
          event.preventDefault();
          $("dialog").close();
          change("Working it out again with the new rule", () => post(`settings/${row.name}`, { value: field.value }, "PUT"));
        } }, h("label", { for: `set-${row.name}` }, LABELS[row.name] ?? row.name), field, h("button", { class: "quiet" }, "Save"), h("p", {}, row.description));
      }),
      h("div", { class: "actions" }, h("button", { type: "button", class: "quiet", onclick: () => {
        $("dialog").close();
        change("Going back to Friday 11 December", () => post("reset", {}));
      } }, "Start again from Friday 11 December"), h("p", { class: "note", style: "flex:1 1 30ch;margin:0" }, "Deletes the issues, receipts, notes and announced trucks made with this page. The contest data stays.")));
  } catch (error) {
    complain(error);
  }
}

/** The handover, or any IRIS BI dashboard with the widgets on the sheets you want. */
async function print() {
  try {
    const boards = await call("dashboards");
    const pick = (id, choices, value) => {
      const field = h("select", { id }, choices.map(([key, text]) => h("option", { value: key }, text)));
      field.value = value ?? choices[0][0];
      return field;
    };
    const board = pick("print-board", boards.map((row) => [row.name, row.title]), "Since Friday/Warehouse");
    const layout = pick("print-layout", [["screen", "One sheet, as on screen"], ["pages", "One sheet per widget, with all numbers"], ["own", "I choose the sheets"]]);
    const paper = pick("print-paper", [["a4", "A4"], ["letter", "Letter"], ["a3", "A3"]]);
    const turn = pick("print-turn", [["landscape", "Landscape"], ["portrait", "Portrait"]]);
    const widgets = h("div", { class: "widgets" });
    const show = () => {
      const list = boards.find((row) => row.name === board.value).widgets, own = layout.value === "own";
      widgets.hidden = !own;
      put(widgets, ...list.map((widget, index) => h("div", { class: "line" }, h("label", { for: `sheet-${index}` }, widget.title),
        Object.assign(pick(`sheet-${index}`, [...list.map((_, number) => [String(number + 1), `Sheet ${number + 1}`]), ["", "Leave out"]], "1"), { name: widget.name }))));
    };
    const field = (text, control) => h("div", {}, h("label", { for: control.id }, text), control);
    board.onchange = layout.onchange = show;
    show();
    openDialog("Print",
      h("p", {}, "The handover: what changed, with a box to tick for every open problem, then the dashboard."),
      h("p", {}, h("a", { class: "button", href: `${API}handover.pdf`, target: "_blank", rel: "noopener" }, "Open the handover")),
      h("h3", {}, "Any IRIS BI dashboard"),
      h("form", { class: "print", onsubmit: (event) => {
        event.preventDefault();
        const wish = new URLSearchParams({ name: board.value, paper: paper.value, orientation: turn.value });
        if (layout.value === "own") {
          const sheets = [];
          for (const { value, name } of widgets.querySelectorAll("select")) if (value) (sheets[value] ??= []).push(name);
          wish.set("sheets", sheets.filter(Boolean).map((sheet) => sheet.join(",")).join(";"));
        } else wish.set("layout", layout.value);
        open(`${API}dashboards.pdf?${wish}`, "_blank", "noopener");
      } }, field("Dashboard", board), field("Sheets", layout), field("Paper", paper), field("Direction", turn), widgets, h("p", {}, h("button", { class: "quiet" }, "Open the dashboard as a PDF"))));
  } catch (error) {
    complain(error);
  }
}

// ---------------------------------------------------------------- page

const workday = (date, step) => {
  const day = new Date(`${date}T12:00:00Z`);
  do day.setUTCDate(day.getUTCDate() + step); while ([0, 6].includes(day.getUTCDay()));
  return day.toISOString().slice(0, 10);
};
const named = (date) => new Date(`${date}T12:00:00`).toLocaleDateString("en-GB", { weekday: "long", day: "numeric", month: "short" });

/** The weekday, and the date where there is room for it. */
const dayName = (date) => { const [weekday, ...rest] = named(date).split(" "); return [weekday, h("span", { class: "date" }, ` ${rest.join(" ")}`)]; };

function moveTo(date) {
  // An earlier day is opened as it was, so what was done after it has to go.
  const done = [page.trucks.bookedIn && plural(page.trucks.bookedIn, "booked truck"), page.changes.done.length && plural(page.changes.done.length, "closed problem")].filter(Boolean).join(" and ");
  if (done && date < page.day.date && !confirm(`Go back to ${named(date)}? Your ${done} will be forgotten.`)) return;
  change(`Opening ${named(date)}`, () => post("day", { date })).then(() => scrollTo({ top: 0 }));
}

async function load() {
  page = await call("handover");
  document.title = `${page.day.name} ${page.day.short} | Since Friday`;
  $("warehouse").textContent = page.warehouse;
  $("day").textContent = named(page.day.date);
  const before = workday(page.day.date, -1), after = workday(page.day.date, 1);
  put($("back"), "‹ ", ...dayName(before));
  $("back").disabled = before < "2026-12-11";
  $("back").onclick = () => moveTo(before);
  put($("forward"), ...dayName(after), " ›");
  $("forward").onclick = () => moveTo(after);
  $("headline").textContent = page.headline;
  $("subline").textContent = subline();
  renderNumbers(); renderChanges(); renderSheet(); renderItems(); renderAnnounced(); renderSuppliers(); renderAir(); renderStock(); renderRevenue();
  $("main").setAttribute("aria-busy", "false");
}

$("lot-form").addEventListener("submit", (event) => { event.preventDefault(); findLot(); });
$("item").addEventListener("change", findLot);
$("open-settings").addEventListener("click", settings);
$("open-print").addEventListener("click", print);
$("dialog-close").addEventListener("click", () => $("dialog").close());
$("dialog").addEventListener("click", (event) => { if (event.target === $("dialog")) $("dialog").close(); });
load().catch(complain);
