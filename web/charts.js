// Small charts without a library. Data goes in through textContent only.

const SVG = "http://www.w3.org/2000/svg";

/** Make an HTML element: h("p", {class: "x", onclick: f}, "text", child, …) */
export function h(tag, props = {}, ...children) {
  const node = document.createElement(tag);
  for (const [key, value] of Object.entries(props)) {
    if (value === undefined || value === null || value === false) continue;
    if (key.startsWith("on")) node.addEventListener(key.slice(2), value);
    else if (key === "class") node.className = value;
    else node.setAttribute(key, value === true ? "" : value);
  }
  node.append(...children.flat().filter((child) => child !== null && child !== undefined && child !== false));
  return node;
}

function s(tag, props, ...children) {
  const node = document.createElementNS(SVG, tag);
  for (const [key, value] of Object.entries(props)) node.setAttribute(key, value);
  node.append(...children);
  return node;
}

const tip = document.getElementById("tip");

export function showTip(event, text) {
  tip.textContent = text;
  tip.hidden = false;
  const { clientX: x, clientY: y } = event;
  tip.style.left = `${Math.min(x + 14, innerWidth - tip.offsetWidth - 8)}px`;
  tip.style.top = `${Math.max(8, y - tip.offsetHeight - 12)}px`;
}

export function hideTip() {
  tip.hidden = true;
}

function withTip(node, text) {
  node.addEventListener("pointermove", (event) => showTip(event, text));
  node.addEventListener("pointerleave", hideTip);
  return node;
}

/** Horizontal bars for a ranked list: [{label, value, text}] */
export function bars(rows) {
  const top = Math.max(...rows.map((row) => row.value), 1);
  return h("table", { class: "fixed" }, h("tbody", {}, rows.map((row) =>
    withTip(h("tr", {},
      h("td", { style: "width:44%" }, row.label),
      h("td", {}, h("div", { class: "meter" }, h("div", { class: "bar", style: `width:${(100 * row.value) / top}%` }))),
      h("td", { class: "n", style: "width:22%" }, row.text)), row.tip ?? `${row.label}: ${row.text}`))));
}

/** One whole in parts: [{label, value, cls}] */
export function parts(rows, format) {
  const total = rows.reduce((sum, row) => sum + row.value, 0) || 1;
  return h("div", {},
    h("div", { class: "parts", role: "img", "aria-label": rows.map((row) => `${row.label} ${format(row.value)}`).join(", ") },
      rows.map((row) => withTip(h("span", { class: row.cls, style: `flex:${row.value / total} 0 0` }),
        `${row.label}: ${format(row.value)} units, ${Math.round((1000 * row.value) / total) / 10}%`))),
    h("table", { style: "margin-top:8px" }, h("tbody", {}, rows.map((row) => h("tr", {},
      h("td", {}, h("span", { class: "legend", style: "display:inline;margin:0;color:inherit" }, h("i", { class: `block ${row.cls}` })), row.label),
      h("td", { class: "n" }, format(row.value)), h("td", { class: "n" }, `${Math.round((1000 * row.value) / total) / 10}%`))))));
}

/** Humidity per hour. hours: [time, inside, outside, temperature][] */
export function humidity(weather) {
  const { hours, limit, spells } = weather;
  const width = 460, height = 190, left = 34, right = 8, top = 10, bottom = 24;
  const x = (index) => left + ((width - left - right) * index) / Math.max(hours.length - 1, 1);
  const y = (value) => top + (height - top - bottom) * (1 - value / 100);
  const path = (column) => hours.map((row, index) => `${index ? "L" : "M"}${x(index).toFixed(1)} ${y(row[column]).toFixed(1)}`).join("");
  const at = new Map(hours.map((row, index) => [row[0], index]));
  const svg = s("svg", { viewBox: `0 0 ${width} ${height}`, role: "img", "aria-label": `Humidity near the dock for the next days. The limit is ${limit}%.` });

  for (const spell of spells) {
    const from = at.get(spell.start) ?? 0, to = at.get(spell.end) ?? hours.length - 1;
    svg.append(s("rect", { class: "spell", x: x(from), y: top, width: Math.max(x(to) - x(from), 2), height: height - top - bottom }));
  }
  for (const value of [0, 50, 100]) {
    svg.append(s("line", { class: "grid", x1: left, x2: width - right, y1: y(value), y2: y(value) }),
      s("text", { x: left - 6, y: y(value) + 4, "text-anchor": "end" }, `${value}%`));
  }
  hours.forEach((row, index) => {
    if (!row[0].endsWith("12:00")) return;
    const day = new Date(`${row[0].slice(0, 10)}T12:00:00`);
    svg.append(s("text", { x: x(index), y: height - 6, "text-anchor": "middle" }, day.toLocaleDateString("en-GB", { weekday: "short", day: "numeric" })));
  });
  svg.append(s("path", { class: "outside", d: path(2) }),
    s("line", { class: "limit", x1: left, x2: width - right, y1: y(limit), y2: y(limit) }),
    s("path", { class: "inside", d: path(1) }));
  const cross = s("line", { class: "cross", y1: top, y2: height - bottom, visibility: "hidden" });
  const cover = s("rect", { x: left, y: top, width: width - left - right, height: height - top - bottom, fill: "transparent" });
  cover.addEventListener("pointermove", (event) => {
    const box = svg.getBoundingClientRect();
    const position = ((event.clientX - box.left) * width) / box.width;
    const index = Math.max(0, Math.min(hours.length - 1, Math.round(((position - left) / (width - left - right)) * (hours.length - 1))));
    const [time, inside, outside, temperature] = hours[index];
    cross.setAttribute("x1", x(index)); cross.setAttribute("x2", x(index)); cross.setAttribute("visibility", "visible");
    showTip(event, `${time.slice(8, 10)} Dec ${time.slice(11)}: ${inside}% inside, ${outside}% and ${temperature} °C outside`);
  });
  cover.addEventListener("pointerleave", () => { cross.setAttribute("visibility", "hidden"); hideTip(); });
  svg.append(cross, cover);
  return svg;
}
