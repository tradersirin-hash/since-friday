/// Store orders with what to pick for them, or what they wait for.
Class SinceFriday.Orders [ Abstract, Final ]
{

/// state: Ready, Waiting or "" for both. due: only orders with a ship date up to this day.
ClassMethod List(state As %String = "", due As %String = "", limit As %Integer = 50) As %DynamicObject
{
	set result = {"asOf": (##class(SinceFriday.Clock).TodayText()), "total": 0, "orders": []}
	set where = " WHERE 1 = 1", values = 0
	if state '= "", '$listfind($listbuild("Ready", "Waiting"), $zconvert(state, "W")) quit {"error": 400, "message": "state must be Ready or Waiting"}
	if state '= "" set where = where_" AND p.state = ?", values = values + 1, values(values) = $zconvert(state, "W")
	if due '= "" {
		set day = $zdateh(due, 3, , , , , , , "")
		if day = "" quit {"error": 400, "message": "due must be a date such as 2026-12-14"}
		set where = where_" AND p.committedShipDate <= ?", values = values + 1, values(values) = day
	}
	set count = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) AS n FROM SinceFriday.OrderPlan p"_where, values...)
	if count.%SQLCODE < 0 $$$ThrowStatus($$$ERROR($$$SQLError, count.%SQLCODE, count.%Message))
	do count.%Next()
	do result.%Set("total", count.n, "number")
	set limit = $select(+limit < 1: 50, limit > 500: 500, 1: limit\1)
	set rows = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP "_limit_" p.orderUid, p.state, p.committedShipDate, p.openValue, p.detail, c.name FROM SinceFriday.OrderPlan p"_
		" JOIN SC_Data.SalesOrder o ON o.uid = p.orderUid LEFT JOIN SC_Data.Customer c ON c.uid = o.customerId"_where_" ORDER BY p.committedShipDate, p.openValue DESC, p.orderUid", values...)
	if rows.%SQLCODE < 0 $$$ThrowStatus($$$ERROR($$$SQLError, rows.%SQLCODE, rows.%Message))
	set today = ##class(SinceFriday.Clock).Today()
	while rows.%Next() {
		set order = {"id": (rows.orderUid), "store": (rows.name), "state": (rows.state), "shipBy": ($zdate(rows.committedShipDate, 3)), "late": (rows.committedShipDate < today), "value": (+rows.openValue)}
		set lines = ##class(%DynamicAbstractObject).%FromJSON(rows.detail)
		set iterator = lines.%GetIterator()
		while iterator.%GetNext(.index, .line) {
			set line.name = ##class(SinceFriday.Rules).ProductName(line.part)
			if line.%IsDefined("lot") {
				set lot = line.lot, bin = ""
				&sql(SELECT locationNumber INTO :bin FROM SC_Data.ProductInventory WHERE uid = :lot)
				set line.bin = bin
			}
		}
		do order.%Set($select(rows.state = "Ready": "pick", 1: "missing"), lines)
		do result.orders.%Push(order)
	}
	quit result
}

}
