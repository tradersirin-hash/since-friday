/// Plain facts about one truck, lot or damp spell, for the issue analysis and for the page.
Class SinceFriday.Facts [ Abstract, Final ]
{

/// Facts for the object an issue is about.
ClassMethod About(objectType As %String, uid As %String) As %DynamicObject
{
	if objectType = "SupplyShipment" quit ..Truck(uid)
	if objectType = "ProductInventory" quit ..Lot(uid)
	if objectType = "DampSpell" quit ..Spell(uid)
	quit {"uid": (uid)}
}

ClassMethod Truck(uid As %String) As %DynamicObject
{
	set facts = {"uid": (uid), "ref": ($extract(uid, 1, 8))}
	set truck = ##class(SC.Core.Util.ScObjectUtil).getObjectByUid("SupplyShipment", uid)
	if '$isobject(truck) quit facts
	set today = ##class(SinceFriday.Clock).Today()
	set facts.supplier = ##class(SinceFriday.Rules).SupplierName(truck.supplierId)
	set facts.supplierId = truck.supplierId
	set carrierId = truck.carrierId, carrier = carrierId
	&sql(SELECT name INTO :carrier FROM SC_Data.Carrier WHERE uid = :carrierId)
	set facts.carrier = $select(SQLCODE = 0: carrier, 1: carrierId)
	set due = ##class(SinceFriday.Clock).Day(truck.estimatedTimeOfArrival)
	set facts.due = $zdate(due, 3), facts.dueName = $extract($zdate(due, 12), 1, 3)_" "_..ShortDate(due)
	do facts.%Set("daysOverdue", today - due, "number")
	do facts.%Set("weekend", '##class(SinceFriday.Clock).IsWorkingDay(due), "boolean")
	set facts.state = ##class(SinceFriday.Rules).TruckState(truck.estimatedTimeOfArrival, truck.actualTimeOfArrival)

	// A supplier that sent a DespatchAdvice told us the lots as well.
	set facts.load = [], told = {}, advice = ##class(SinceFriday.UBL.DespatchAdvice).ContentOf(uid)
	if $isobject(advice) {
		set iterator = advice.lines.%GetIterator()
		while iterator.%GetNext(.index, .line) { do told.%Set(line.line, line) }
	}
	&sql(DECLARE load CURSOR FOR SELECT l.lineNumber, l.productId, p.name, l.quantityShipped, s.ordersDueSoon INTO :number, :part, :name, :quantity, :soon
		FROM SC_Data.SupplyShipmentLine l LEFT JOIN SC_Data.Product p ON p.uid = l.productId LEFT JOIN SinceFriday.ShortPart s ON s.productId = l.productId
		WHERE l.supplyShipmentId = :uid ORDER BY s.ordersDueSoon DESC, l.quantityShipped DESC)
	&sql(OPEN load)
	for {
		&sql(FETCH load)
		quit:SQLCODE
		set line = {"line": (number), "part": (part), "name": (name), "quantity": (+quantity), "short": (+soon > 0)}, said = told.%Get(number)
		if $isobject(said) set line.lotNumber = said.lotNumber, line.expires = said.expires
		do facts.load.%Push(line)
	}
	&sql(CLOSE load)

	set effect = ##class(SinceFriday.TruckEffect).%OpenId(uid)
	do facts.%Set("ordersReleased", $select($isobject(effect): effect.ordersReleased, 1: 0), "number")
	do facts.%Set("releasedDueSoon", $select($isobject(effect): effect.releasedDueSoon, 1: 0), "number")
	do facts.%Set("valueReleased", $select($isobject(effect): effect.valueReleased, 1: 0), "number")

	// Where was it last seen, and how much of the way was left?
	set warehouse = ..Coordinates(truck.destinationLocationId), origin = ..Coordinates(truck.originLocationId)
	if truck.latestCoordinate '= "", warehouse '= "" {
		set left = ..Distance(truck.latestCoordinate, warehouse)
		do facts.%Set("kmLeft", $number(left, 0), "number")
		if origin '= "" {
			set total = ..Distance(origin, warehouse)
			do facts.%Set("kmTotal", $number(total, 0), "number")
			do facts.%Set("travelled", $select(total > 0: $number(100 * (1 - (left / total)), 0, 0, 100), 1: 100), "number")
		}
	}
	set facts.situation = ..Situation(facts)
	quit facts
}

/// Near the warehouse, under way, barely left, or unknown: decides who to ask first.
ClassMethod Situation(facts As %DynamicObject) As %String
{
	if 'facts.%IsDefined("kmLeft") quit "unknown"
	if facts.kmLeft <= 100 quit "near"
	if facts.%IsDefined("travelled"), facts.travelled < 25 quit "barely left"
	quit "under way"
}

ClassMethod Lot(uid As %String) As %DynamicObject
{
	set facts = {"uid": (uid), "ref": ($extract(uid, 1, 8))}
	set lot = ##class(SC.Core.Util.ScObjectUtil).getObjectByUid("ProductInventory", uid)
	if '$isobject(lot) quit facts
	set today = ##class(SinceFriday.Clock).Today()
	set facts.part = lot.productId, facts.name = ##class(SinceFriday.Rules).ProductName(lot.productId)
	do facts.%Set("quantity", +lot.quantity, "number")
	do facts.%Set("value", $number(lot.quantity * ##class(SinceFriday.Rules).UnitCost(lot.productId), 2), "number")
	set facts.bin = lot.locationNumber
	if lot.expirationDate '= "" {
		set facts.expires = $extract(lot.expirationDate, 1, 10)
		set facts.expiresName = ..ShortDate(##class(SinceFriday.Clock).Day(lot.expirationDate))
		do facts.%Set("daysLeft", ##class(SinceFriday.Rules).DaysLeft(lot.expirationDate, today), "number")
	}
	set facts.state = ##class(SinceFriday.Rules).LotState(lot.expirationDate)
	set facts.crossing = ##class(SinceFriday.Rules).LotCrossing(lot.expirationDate)

	// Orders the plan packs from this lot.
	set (orders, units, value) = 0, pattern = "%"_uid_"%"
	&sql(DECLARE takers CURSOR FOR SELECT detail, openValue INTO :detail, :openValue FROM SinceFriday.OrderPlan WHERE state = 'Ready' AND detail LIKE :pattern)
	&sql(OPEN takers)
	for {
		&sql(FETCH takers)
		quit:SQLCODE
		set orders = orders + 1, value = value + openValue
		set iterator = ##class(%DynamicAbstractObject).%FromJSON(detail).%GetIterator()
		while iterator.%GetNext(.index, .pick) { if pick.lot = uid set units = units + pick.quantity }
	}
	&sql(CLOSE takers)
	do facts.%Set("orders", orders, "number"), facts.%Set("unitsForOrders", units, "number"), facts.%Set("orderValue", $number(value, 2), "number")
	set facts.situation = $select(facts.state '= "Last day to ship": "too late", orders > 0: "orders can use it", 1: "no order needs it")
	quit facts
}

ClassMethod Spell(uid As %String) As %DynamicObject
{
	set facts = {"uid": (uid), "ref": (uid)}
	set spell = ##class(SC.Core.Util.ScObjectUtil).getObjectByUid("DampSpell", uid)
	if '$isobject(spell) quit facts
	set facts.start = spell.startTime, facts.end = spell.endTime
	set facts.startName = ..ShortMoment(spell.startTime), facts.endName = ..ShortMoment(spell.endTime)
	do facts.%Set("hours", spell.hours, "number"), facts.%Set("peak", spell.peakHumidity, "number")
	set facts.peakName = ..ShortMoment(spell.peakTime), facts.source = spell.source, facts.issued = $extract(spell.forecastIssued, 1, 10)
	set facts.state = ##class(SinceFriday.Rules).SpellState(spell.startTime, spell.endTime, spell.withdrawn)
	// Already damp at the opening hour (06:00) of the business day?
	set opening = ##class(SinceFriday.Clock).TodayText()_" 06:00:00"
	set facts.situation = $select(spell.startTime ] opening: "coming", 1: "now")

	// Stock that lies in the way: zones the outside air reaches, parts that tolerate less than the peak.
	set facts.lots = [], (count, units, value) = 0, peak = spell.peakHumidity, site = spell.siteLocationId
	&sql(DECLARE exposed CURSOR FOR
		SELECT i.uid, i.productId, p.name, i.quantity, i.locationNumber, z.name, c.maxHumidity, c.effect, i.expirationDate
		INTO :lot, :part, :name, :quantity, :bin, :zone, :tolerates, :effect, :expires
		FROM SC_Data.ProductInventory i
		JOIN SinceFriday.Zone z ON z.code = $PIECE(i.locationNumber, '-', 1)
		JOIN SinceFriday.Care c ON c.productId = i.productId
		JOIN SC_Data.Product p ON p.uid = i.productId
		WHERE i.siteLocationId = :site AND z.outsideAir = 1 AND c.maxHumidity < :peak AND i.quantity > 0
		ORDER BY c.maxHumidity, i.quantity DESC)
	&sql(OPEN exposed)
	for {
		&sql(FETCH exposed)
		quit:SQLCODE
		// No point in saving what can no longer ship.
		continue:'##class(SinceFriday.Rules).CanShip(expires, ##class(SinceFriday.Clock).Today())
		set worth = quantity * ##class(SinceFriday.Rules).UnitCost(part)
		set count = count + 1, units = units + quantity, value = value + worth
		do facts.lots.%Push({"lot": (lot), "ref": ($extract(lot, 1, 8)), "name": (name), "quantity": (+quantity), "bin": (bin), "zone": (zone), "tolerates": (+tolerates), "effect": (effect), "value": (+$number(worth, 2))})
	}
	&sql(CLOSE exposed)
	do facts.%Set("lotCount", count, "number"), facts.%Set("units", units, "number"), facts.%Set("value", $number(value, 2), "number")
	quit facts
}

// ---------------------------------------------------------------- small helpers

/// "1,560"
ClassMethod Count(number As %Integer) As %String
{
	quit $fnumber(number, ",")
}

/// "1 day", "1,560 lots"
ClassMethod Plural(number As %Integer, noun As %String) As %String
{
	quit $fnumber(number, ",")_" "_noun_$select(number = 1: "", 1: "s")
}

/// "12 Dec"
ClassMethod ShortDate(day As %Integer) As %String
{
	set date = $zdate(day, 3)
	quit +$piece(date, "-", 3)_" "_$piece("Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec", " ", +$piece(date, "-", 2))
}

/// "Mon 14 Dec 02:00"
ClassMethod ShortMoment(timestamp As %String) As %String
{
	if timestamp = "" quit ""
	set day = ##class(SinceFriday.Clock).Day(timestamp)
	quit $extract($zdate(day, 12), 1, 3)_" "_..ShortDate(day)_" "_$extract(timestamp, 12, 16)
}

ClassMethod Coordinates(locationUid As %String) As %String
{
	set place = ""
	&sql(SELECT coordinates INTO :place FROM SC_Data.Location WHERE uid = :locationUid)
	quit $select(SQLCODE = 0: place, 1: "")
}

/// Distance in km as the crow flies between two "latitude,longitude" texts.
ClassMethod Distance(from As %String, to As %String) As %Numeric
{
	set rad = $zpi / 180
	set lat1 = $piece(from, ",", 1) * rad, lon1 = $zstrip($piece(from, ",", 2), "<>W") * rad
	set lat2 = $piece(to, ",", 1) * rad, lon2 = $zstrip($piece(to, ",", 2), "<>W") * rad
	set a = ($zsin((lat2 - lat1) / 2) ** 2) + ($zcos(lat1) * $zcos(lat2) * ($zsin((lon2 - lon1) / 2) ** 2))
	quit 12742 * $zarcsin($zsqr(a))
}

}
