/// Everything the page needs, in one answer. One call per page keeps the free edition's eight
/// licence units free for other people.
Class SinceFriday.Handover [ Abstract, Final ]
{

ClassMethod Today() As %DynamicObject
{
	set today = ##class(SinceFriday.Clock).Today(), next = ##class(SinceFriday.Clock).Next(today)
	set shift = ##class(SinceFriday.Shift).%OpenId(today)
	set previous = $select($isobject(shift): shift.previous, 1: "")

	set page = {}
	set page.day = ..Day(today), page.next = ..Day(next)
	set page.previous = $select(previous = "": "", 1: ..Day(previous))
	set page.openedAt = $select($isobject(shift): shift.openedAt, 1: "")
	set page.warehouse = ##class(SC.Core.Util.ScObjectUtil).getObjectByUid("Location", ##class(SinceFriday.Config).Get("location")).name
	set page.rule = {"minDays": (+##class(SinceFriday.Config).Get("minDays")), "boundary": (##class(SinceFriday.Config).Get("boundary"))}
	set page.changes = ##class(SinceFriday.Issues).Changes()
	set page.numbers = ##class(SinceFriday.Numbers).All()
	set page.before = ..Before(previous)
	set page.suppliers = ##class(SinceFriday.Numbers).Suppliers()
	set page.revenue = ..Ranked(##class(SinceFriday.Numbers).Value("SinceFridayRevenue", "product"))
	set page.stock = ##class(SinceFriday.Numbers).Value("SinceFridayUnshippableStock", "state")
	set page.shortParts = ..ShortParts()
	set page.trucks = ..Trucks(today, next, previous)
	set page.announced = ##class(SinceFriday.UBL.DespatchAdvice).List()
	set page.weather = ..Weather(today)
	set page.items = ##class(SinceFriday.Lots).Items()
	set page.headline = ..Headline(page)
	quit page
}

/// The answer to "how bad is it?" in two sentences.
ClassMethod Headline(page As %DynamicObject) As %String
{
	set changes = page.changes, due = page.numbers.dueNow
	if $isobject(page.previous) {
		set said = ""
		if changes.new.%Size() set said = said_$listbuild(##class(SinceFriday.Facts).Plural(changes.new.%Size(), "new problem"))
		if changes.worse.%Size() set said = said_$listbuild(changes.worse.%Size()_" got worse")
		if changes.cleared.%Size() set said = said_$listbuild(changes.cleared.%Size()_" cleared")
		if changes.done.%Size() set said = said_$listbuild(changes.done.%Size()_" done")
		set first = $select(said = "": "Nothing changed since "_page.previous.name_".", 1: "Since "_page.previous.name_": "_$listtostring(said, ", ")_".")
	} else {
		set first = ##class(SinceFriday.Facts).Plural(changes.open.%Size(), "open problem")_" before you go home."
	}
	set blocked = due.whole - due.part
	if blocked = 0 quit first_" All "_due.whole_" orders due by today can be packed."
	set scarce = "", iterator = page.shortParts.%GetIterator()
	if iterator.%GetNext(.index, .part), part.ordersDueSoon > 0 set scarce = ": not enough "_part.name
	quit first_" "_due.part_" of "_due.whole_" orders due by today can be packed, "_blocked_" cannot"_scarce_"."
}

ClassMethod Day(day As %Integer) As %DynamicObject
{
	quit {"date": ($zdate(day, 3)), "name": (##class(SinceFriday.Clock).DayName(day)), "short": (##class(SinceFriday.Facts).ShortDate(day))}
}

/// The headline numbers as they were when the last working day ended.
ClassMethod Before(previous As %Integer) As %DynamicObject
{
	if previous = "" quit ""
	set shift = ##class(SinceFriday.Shift).%OpenId(previous)
	if '$isobject(shift) || (shift.numbers.Size = 0) quit ""
	quit ##class(%DynamicAbstractObject).%FromJSON(shift.numbers)
}

/// Highest value first.
ClassMethod Ranked(values As %DynamicArray) As %DynamicArray
{
	set iterator = values.%GetIterator()
	while iterator.%GetNext(.index, .row) { set order(-row.value, index) = row }
	set result = [], value = ""
	for {
		set value = $order(order(value)) quit:value=""
		set index = ""
		for {
			set index = $order(order(value, index)) quit:index=""
			do result.%Push(order(value, index))
		}
	}
	quit result
}

ClassMethod ShortParts() As %DynamicArray
{
	set result = []
	&sql(DECLARE parts CURSOR FOR SELECT s.productId, p.name, s.onShelf, s.needed, s.ordersWaiting, s.ordersDueSoon
		INTO :part, :name, :shelf, :needed, :waiting, :soon
		FROM SinceFriday.ShortPart s JOIN SC_Data.Product p ON p.uid = s.productId ORDER BY s.ordersDueSoon DESC, s.ordersWaiting DESC)
	&sql(OPEN parts)
	for {
		&sql(FETCH parts)
		quit:SQLCODE
		do result.%Push({"part": (part), "name": (name), "onShelf": (+shelf), "needed": (+needed), "ordersWaiting": (+waiting), "ordersDueSoon": (+soon)})
	}
	&sql(CLOSE parts)
	quit result
}

/// Trucks without a receipt: overdue, due today, due on the days off.
ClassMethod Trucks(today As %Integer, next As %Integer, previous As %Integer) As %DynamicObject
{
	set location = ##class(SinceFriday.Config).Get("location")
	set (overdue, dueToday, daysOff, whileAway) = 0
	&sql(DECLARE road CURSOR FOR SELECT estimatedTimeOfArrival INTO :due FROM SC_Data.SupplyShipment WHERE actualTimeOfArrival IS NULL AND destinationLocationId = :location)
	&sql(OPEN road)
	for {
		&sql(FETCH road)
		quit:SQLCODE
		set day = ##class(SinceFriday.Clock).Day(due) continue:day=""
		if day < today set overdue = overdue + 1
		if day = today set dueToday = dueToday + 1
		if day > today, day < next set daysOff = daysOff + 1
		if previous '= "", day > previous, day < today set whileAway = whileAway + 1
	}
	&sql(CLOSE road)
	&sql(SELECT COUNT(*), SUM(fromSheet) INTO :booked, :sheet FROM SinceFriday.Dock)
	quit {"overdue": (+overdue), "dueToday": (+dueToday), "dueOnDaysOff": (+daysOff), "dueWhileAway": (+whileAway), "bookedIn": (+booked), "fromSheet": (+sheet)}
}

/// Humidity inside and outside per hour around the business date, and the damp spells.
ClassMethod Weather(today As %Integer) As %DynamicObject
{
	set status = ##class(SinceFriday.Weather.Status).Current()
	set result = {"source": (status.source), "issued": ($select(status.issued = "": "", 1: $zdate(status.issued, 3))), "receivedAt": (status.receivedAt), "error": ($replace(status.error, "ERROR #5001: ", ""))}
	set result.limit = +##class(SinceFriday.Config).Get("dampLimit"), result.indoorTemperature = +##class(SinceFriday.Config).Get("indoorTemperature")
	set result.hours = []
	set location = ##class(SinceFriday.Config).Get("location"), from = $zdate(today, 3)_" 00:00:00", to = $zdate(today + 5, 3)_" 00:00:00"
	&sql(DECLARE hours CURSOR FOR SELECT readingTime, indoorHumidity, outdoorHumidity, outdoorTemperature INTO :time, :inside, :outside, :temperature
		FROM SC_Data.HumidityReading WHERE siteLocationId = :location AND readingTime >= :from AND readingTime < :to ORDER BY readingTime)
	&sql(OPEN hours)
	for {
		&sql(FETCH hours)
		quit:SQLCODE
		do result.hours.%Push([($extract(time, 1, 16)), (+inside), (+outside), (+temperature)])
	}
	&sql(CLOSE hours)
	set result.spells = []
	&sql(DECLARE spells CURSOR FOR SELECT startTime, endTime, peakHumidity INTO :start, :end, :peak FROM SC_Data.DampSpell
		WHERE siteLocationId = :location AND withdrawn = 0 AND endTime >= :from ORDER BY startTime)
	&sql(OPEN spells)
	for {
		&sql(FETCH spells)
		quit:SQLCODE
		do result.spells.%Push({"start": ($extract(start, 1, 16)), "end": ($extract(end, 1, 16)), "peak": (+peak)})
	}
	&sql(CLOSE spells)
	quit result
}

}
