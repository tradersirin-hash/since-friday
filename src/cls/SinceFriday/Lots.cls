/// Which lot to pick next. The answer to GET /sincefriday/api/v1/lots/next.
Class SinceFriday.Lots [ Abstract, Final ]
{

/// The lot of an item that expires next and may still ship, and why every earlier lot was skipped.
/// item is a product id or its name. Empty arguments fall back to the settings.
ClassMethod Next(item As %String, asOf As %String = "", minDays As %String = "", boundary As %String = "") As %DynamicObject
{
	set uid = ..FindItem(item)
	if uid = "" quit {"error": 404, "message": ("There is no item called "_item)}
	if asOf = "" set asOf = ##class(SinceFriday.Clock).TodayText()
	set day = $zdateh(asOf, 3, , , , , , , "")
	if (day = "") || (asOf '?4n1"-"2n1"-"2n) quit {"error": 400, "message": "asOf must be a date such as 2026-12-11"}
	if minDays = "" set minDays = ##class(SinceFriday.Config).Get("minDays")
	if (minDays '?1.4n) quit {"error": 400, "message": "minDays must be a whole number of days"}
	if boundary = "" set boundary = ##class(SinceFriday.Config).Get("boundary")
	if (boundary '= "skip") && (boundary '= "ship") quit {"error": 400, "message": "boundary must be skip or ship"}

	set answer = {"item": (uid), "name": (##class(SinceFriday.Rules).ProductName(uid)), "asOf": (asOf), "minDays": (+minDays), "boundary": (boundary)}
	set answer.rule = "A lot ships when it has "_$select(boundary = "ship": +minDays_" days or more", 1: "more than "_+minDays_" days")_" left on "_asOf_"."
	set answer.lot = "", answer.skipped = [], answer.after = []

	set location = ##class(SinceFriday.Config).Get("location")
	// Lots without an expiry date (just booked in, or packaging) come last. Same day: empty the smaller lot first.
	&sql(DECLARE shelf CURSOR FOR
		SELECT uid, quantity, locationNumber, expirationDate, CASE WHEN expirationDate IS NULL THEN 1 ELSE 0 END AS undated
		INTO :lot, :quantity, :bin, :expires, :undated
		FROM SC_Data.ProductInventory WHERE productId = :uid AND siteLocationId = :location AND quantity > 0
		ORDER BY undated, expirationDate, quantity, uid)
	&sql(OPEN shelf)
	for {
		&sql(FETCH shelf)
		quit:SQLCODE
		set row = {"id": (lot), "quantity": (+quantity), "bin": (bin), "expires": ($select(expires = "": "", 1: $extract(expires, 1, 10)))}
		set left = ##class(SinceFriday.Rules).DaysLeft(expires, day)
		do row.%Set("daysLeft", left, $select(left = "": "null", 1: "number"))
		if ##class(SinceFriday.Rules).CanShip(expires, day, minDays, boundary) {
			if expires '= "" set row.lastShipDay = $zdate(##class(SinceFriday.Clock).Day(expires) - minDays - (boundary = "skip"), 3)
			if '$isobject(answer.lot) { set answer.lot = row } else { do answer.after.%Push(row) }
		} else {
			set row.reason = $select(left < 0: "Expired "_##class(SinceFriday.Facts).Plural(-left, "day")_" ago", left = 0: "Expires today", left = +minDays: "Exactly "_##class(SinceFriday.Facts).Plural(left, "day")_" left, the rule asks for more", 1: "Only "_##class(SinceFriday.Facts).Plural(left, "day")_" left")
			if left = -1 set row.reason = "Expired yesterday"
			do answer.skipped.%Push(row)
		}
	}
	&sql(CLOSE shelf)
	if '$isobject(answer.lot) {
		do answer.%Set("lot", "", "null")
		set answer.message = $select(answer.skipped.%Size(): "No lot of this item may ship. All of them are expired or too close to their expiry date.", 1: "This item is not on the shelf.")
	}
	quit answer
}

/// Product id for an id or a name, in any case. "" when there is none.
ClassMethod FindItem(item As %String) As %String
{
	set item = $zstrip(item, "<>W"), uid = ""
	if item = "" quit ""
	&sql(SELECT TOP 1 uid INTO :uid FROM SC_Data.Product WHERE uid = :item OR name = :item)
	quit $select(SQLCODE = 0: uid, 1: "")
}

/// Items with at least one lot, for the list on the page.
ClassMethod Items() As %DynamicArray
{
	set result = [], location = ##class(SinceFriday.Config).Get("location")
	&sql(DECLARE items CURSOR FOR SELECT p.uid, p.name INTO :uid, :name FROM SC_Data.Product p
		WHERE EXISTS (SELECT 1 FROM SC_Data.ProductInventory i WHERE i.productId = p.uid AND i.siteLocationId = :location AND i.quantity > 0)
		ORDER BY p.name)
	&sql(OPEN items)
	for {
		&sql(FETCH items)
		quit:SQLCODE
		do result.%Push({"id": (uid), "name": (name)})
	}
	&sql(CLOSE items)
	quit result
}

}
