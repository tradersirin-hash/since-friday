/// Works out which open store orders can be packed today and which part holds up the others.
/// The calculation itself is in src/python/sincefriday_plan.py (Embedded Python).
Class SinceFriday.Plan [ Abstract, Final ]
{

/// Rebuild the plan for the current business date. Call it after the date, the stock or an order changes.
ClassMethod Rebuild() As %Status
{
	set status = $$$OK
	tstart
	try {
		&sql(DELETE FROM SinceFriday.OrderPlan)
		&sql(DELETE FROM SinceFriday.ShortPart)
		&sql(DELETE FROM SinceFriday.TruckEffect)
		set today = ##class(SinceFriday.Clock).Today()
		do ..Calculate(today, ##class(SinceFriday.Config).Get("minDays"), ##class(SinceFriday.Config).Get("boundary"), today + ##class(SinceFriday.Config).Get("horizonDays"), ##class(SinceFriday.Config).Get("location"))
		tcommit
	} catch error {
		trollback
		set status = error.AsStatus()
	}
	quit status
}

ClassMethod Calculate(today As %Integer, minDays As %Integer, boundary As %String, horizon As %Integer, location As %String) [ Language = python, Private ]
{
    import json
    from collections import defaultdict

    import iris
    from sincefriday_plan import allocate

    minimum = int(minDays) if boundary == "ship" else int(minDays) + 1
    lots = [
        (part, lot, int(day) if day not in (None, "") else None, float(quantity))
        for part, lot, day, quantity in iris.sql.exec(
            "SELECT productId, uid, CAST(expirationDate AS DATE), quantity FROM SC_Data.ProductInventory "
            "WHERE siteLocationId = ? AND quantity > 0",
            location,
        )
    ]
    lots = [lot for lot in lots if lot[2] is None or lot[2] - int(today) >= minimum]

    recipes = defaultdict(dict)
    for product, part, quantity in iris.sql.exec(
        "SELECT productId, itemId, quantity FROM SC_Data.BOM WHERE isAlternate IS NULL OR isAlternate = 0"
    ):
        recipes[product][part] = float(quantity)

    orders = {}
    value = defaultdict(float)
    for order, committed, placed, product, ordered, shipped, line_value in iris.sql.exec(
        "SELECT o.uid, CAST(o.committedShipDate AS DATE), CAST(o.orderPlacedDate AS DATE), l.productId, l.quantity, "
        "(SELECT SUM(s.quantityShipped) FROM SC_Data.SalesShipmentLine s WHERE s.salesOrderLineId = l.uid), l.value "
        "FROM SC_Data.SalesOrder o JOIN SC_Data.SalesOrderLine l ON l.salesOrderId = o.uid "
        "WHERE o.orderStatus IN ('Open', 'PartialShip')"
    ):
        left = float(ordered or 0) - float(shipped or 0)
        if left <= 0:
            continue
        row = orders.setdefault(order, (order, int(committed), int(placed), defaultdict(float)))
        row[3][product] += left
        value[order] += float(line_value or 0) * left / float(ordered)

    plans, shortages = allocate(list(orders.values()), recipes, lots)

    for uid, plan in plans.items():
        if plan["ready"]:
            detail = [{"part": p, "lot": lot, "quantity": q} for p, lot, q in plan["picks"]]
        else:
            detail = [{"part": p, "missing": q} for p, q in sorted(plan["missing"].items())]
        iris.sql.exec(
            "INSERT INTO SinceFriday.OrderPlan (orderUid, state, waitsFor, committedShipDate, openValue, detail) "
            "VALUES (?, ?, ?, ?, ?, ?)",
            uid, "Ready" if plan["ready"] else "Waiting", plan["waits_for"] or "", orders[uid][1],
            round(value[uid], 2), json.dumps(detail),
        )
    for part, gap in shortages.items():
        soon = sum(1 for uid in gap["waiting"] if orders[uid][1] <= int(horizon))
        iris.sql.exec(
            "INSERT INTO SinceFriday.ShortPart (productId, onShelf, needed, ordersWaiting, ordersDueSoon) VALUES (?, ?, ?, ?, ?)",
            part, gap["on_shelf"], gap["needed"], len(gap["waiting"]), soon,
        )

    # What would each truck on the road change? Its goods count as fresh: the shipment lines have no expiry date.
    trucks = defaultdict(list)
    for truck, part, quantity in iris.sql.exec(
        "SELECT s.uid, l.productId, l.quantityShipped FROM SC_Data.SupplyShipment s "
        "JOIN SC_Data.SupplyShipmentLine l ON l.supplyShipmentId = s.uid "
        "WHERE s.actualTimeOfArrival IS NULL AND s.destinationLocationId = ?",
        location,
    ):
        trucks[truck].append((part, "truck " + truck, None, float(quantity)))
    waiting = [uid for uid, plan in plans.items() if not plan["ready"]]
    for truck, load in trucks.items():
        if not any(part in shortages for part, _lot, _day, _quantity in load):
            continue
        after, _ = allocate(list(orders.values()), recipes, lots + load)
        released = [uid for uid in waiting if after[uid]["ready"]]
        iris.sql.exec(
            "INSERT INTO SinceFriday.TruckEffect (shipmentUid, ordersReleased, releasedDueSoon, valueReleased) VALUES (?, ?, ?, ?)",
            truck, len(released), sum(1 for uid in released if orders[uid][1] <= int(horizon)),
            round(sum(value[uid] for uid in released), 2),
        )
}

}
