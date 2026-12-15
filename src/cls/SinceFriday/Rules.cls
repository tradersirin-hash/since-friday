/// The warehouse rules, each in one place. The cubes, the REST service and the pages all call these
/// methods, so a number can only have one definition. All of them work on calendar days.
Class SinceFriday.Rules [ Abstract, Final ]
{

// ---------------------------------------------------------------- lots

/// Days until the lot expires, counted from the given day. "" when the lot has no expiry date.
ClassMethod DaysLeft(expirationDate As %String, day As %Integer) As %Integer
{
	if expirationDate = "" quit ""
	quit ##class(SinceFriday.Clock).Day(expirationDate) - day
}

/// Can this lot be packed for a customer on the given day?
ClassMethod CanShip(expirationDate As %String, day As %Integer, minDays As %Integer = "", boundary As %String = "") As %Boolean
{
	if expirationDate = "" quit 1
	if minDays = "" set minDays = ##class(SinceFriday.Config).Get("minDays")
	if boundary = "" set boundary = ##class(SinceFriday.Config).Get("boundary")
	set left = ..DaysLeft(expirationDate, day)
	quit $select(boundary = "ship": left >= minDays, 1: left > minDays)
}

/// State of a lot today: Expired, Too old to ship, Last day to ship (it cannot ship on the next
/// working day), or Good.
ClassMethod LotState(expirationDate As %String) As %String
{
	set today = ##class(SinceFriday.Clock).Today()
	if expirationDate '= "", ..DaysLeft(expirationDate, today) < 0 quit "Expired"
	if '..CanShip(expirationDate, today) quit "Too old to ship"
	if '..CanShip(expirationDate, ##class(SinceFriday.Clock).Next(today)) quit "Last day to ship"
	quit "Good"
}

/// Does the lot cross the shipping line on this watch? Worth an issue are lots that will cross it
/// before the next working day and lots that crossed it since we started to look (setting
/// watchFrom). The issue stays open until somebody moves the lot, so old news does not close itself.
ClassMethod LotCrossing(expirationDate As %String) As %String
{
	if expirationDate = "" quit "No"
	set today = ##class(SinceFriday.Clock).Today()
	if ..DaysLeft(expirationDate, today) < 0 quit "No"
	if ..LotState(expirationDate) = "Last day to ship" quit "Crosses before the next working day"
	if ..CanShip(expirationDate, today) quit "No"
	if '..CanShip(expirationDate, $zdateh(##class(SinceFriday.Config).Get("watchFrom"), 3) - 1) quit "No"
	quit $select(..CanShip(expirationDate, ##class(SinceFriday.Clock).Previous(today)): "Crossed since the last working day", 1: "Crossed earlier")
}

// ---------------------------------------------------------------- inbound trucks

/// Delivered, Overdue (expected before today, no receipt), Due today, or On the way.
ClassMethod TruckState(estimatedArrival As %String, actualArrival As %String) As %String
{
	if actualArrival '= "" quit "Delivered"
	set due = ##class(SinceFriday.Clock).Day(estimatedArrival), today = ##class(SinceFriday.Clock).Today()
	if due = "" quit "On the way"
	quit $select(due < today: "Overdue", due = today: "Due today", 1: "On the way")
}

/// On time, Late or Not delivered, measured against the given date (requested or committed).
ClassMethod OnTime(actualArrival As %String, targetArrival As %String) As %String
{
	if actualArrival = "" quit "Not delivered"
	if targetArrival = "" quit "No date to compare"
	set late = ##class(SinceFriday.Clock).Day(actualArrival) - ##class(SinceFriday.Clock).Day(targetArrival)
	quit $select(late > 0: "Late", 1: "On time")
}

/// Yes when the truck carries a part that orders due soon are waiting for.
ClassMethod CarriesShortPart(shipmentUid As %String) As %String
{
	&sql(SELECT COUNT(*) INTO :lines FROM SC_Data.SupplyShipmentLine l, SinceFriday.ShortPart p
		WHERE l.supplyShipmentId = :shipmentUid AND p.productId = l.productId AND p.ordersDueSoon > 0)
	quit $select(SQLCODE = 0 && (lines > 0): "Yes", 1: "No")
}

// ---------------------------------------------------------------- store orders

ClassMethod IsOpen(orderStatus As %String) As %Boolean
{
	quit $listfind($listbuild("OPEN", "PARTIALSHIP"), $zconvert(orderStatus, "U")) > 0
}

/// Late (open and past the ship date we committed to), Due today, Later, or Shipped.
ClassMethod OrderState(orderStatus As %String, committedShipDate As %String) As %String
{
	if '..IsOpen(orderStatus) quit "Shipped"
	set due = ##class(SinceFriday.Clock).Day(committedShipDate), today = ##class(SinceFriday.Clock).Today()
	if due = "" quit "Later"
	quit $select(due < today: "Late", due = today: "Due today", 1: "Later")
}

/// Ready, Waiting or Nothing to pack, as worked out by SinceFriday.Plan.
ClassMethod OrderReadiness(orderUid As %String) As %String
{
	set plan = ##class(SinceFriday.OrderPlan).%OpenId(orderUid)
	quit $select($isobject(plan): plan.state, 1: "Nothing to pack")
}

/// The part an order waits for, by name.
ClassMethod OrderWaitsFor(orderUid As %String) As %String
{
	set plan = ##class(SinceFriday.OrderPlan).%OpenId(orderUid)
	if '$isobject(plan) || (plan.waitsFor = "") quit "Nothing"
	quit ..ProductName(plan.waitsFor)
}

// ---------------------------------------------------------------- damp spells

/// Past (ended before today), Withdrawn, or Now or ahead. Only the last kind is worth an issue.
ClassMethod SpellState(startTime As %String, endTime As %String, withdrawn As %Boolean = 0) As %String
{
	if withdrawn quit "Withdrawn"
	quit $select(##class(SinceFriday.Clock).Day(endTime) < ##class(SinceFriday.Clock).Today(): "Past", 1: "Now or ahead")
}

// ---------------------------------------------------------------- names

ClassMethod ProductName(uid As %String) As %String
{
	quit ..Name("Product", uid)
}

ClassMethod SupplierName(uid As %String) As %String
{
	quit ..Name("Supplier", uid)
}

ClassMethod CustomerName(uid As %String) As %String
{
	quit ..Name("Customer", uid)
}

ClassMethod Name(table As %String, uid As %String) As %String [ Private ]
{
	if uid = "" quit ""
	if table = "Product" { &sql(SELECT name INTO :name FROM SC_Data.Product WHERE uid = :uid) }
	elseif table = "Supplier" { &sql(SELECT name INTO :name FROM SC_Data.Supplier WHERE uid = :uid) }
	else { &sql(SELECT name INTO :name FROM SC_Data.Customer WHERE uid = :uid) }
	quit $select(SQLCODE = 0 && (name '= ""): name, 1: uid)
}

/// Unit cost of a part: the average price paid on purchase order lines. The data has no cost
/// price on the product itself.
ClassMethod UnitCost(productId As %String) As %Numeric
{
	set cost = $get(^||SinceFriday.Cost(productId))
	if cost = "" {
		&sql(SELECT SUM(value) / NULLIF(SUM(quantity), 0) INTO :cost FROM SC_Data.PurchaseOrderLine WHERE productId = :productId)
		set cost = $select(SQLCODE = 0: +cost, 1: 0), ^||SinceFriday.Cost(productId) = cost
	}
	quit cost
}

}
