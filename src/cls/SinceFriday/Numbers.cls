/// The dashboard numbers. Each one comes from a Business KPI through SCO's own KPI service, so the
/// page, the native dashboard and GET /api/SC/scbi/v1/kpi/values/{name} can never disagree.
Class SinceFriday.Numbers [ Abstract, Final ]
{

/// Value of a KPI. SCO rounds percentages up to whole numbers (intersystems-community/sco-bug-reports,
/// 23), so we divide the raw counts it returns next to them.
ClassMethod Value(kpi As %String, dimension As %String = "") As %DynamicArray [ PublicList = (%request, %response) ]
{
	new %request, %response
	set %request = ##class(%CSP.Request).%New(), %response = ##class(%CSP.Response).%New()
	if dimension '= "" do %request.Insert("expandDimension", dimension)
	// Called from ObjectScript, SCO's method also writes its request object to the current device.
	set device = $io, null = ##class(%Library.Device).GetNullDevice(), result = []
	open null use null
	try {
		set answer = ##class(SC.Core.API.KPI.KpiApiImpl).GetKpiValue(kpi)
	} catch error {
		use device
		throw error
	}
	use device
	if '$isobject(answer) || '$isobject(answer.values) quit result
	set iterator = answer.values.%GetIterator()
	while iterator.%GetNext(.index, .row) {
		set entry = {"label": (row.label)}
		if $isobject(row.details) {
			set part = +row.details.rawValue, whole = +row.details.baseValue
			do entry.%Set("part", part, "number"), entry.%Set("whole", whole, "number")
			do entry.%Set("value", $select(whole: $number(100 * part / whole, 1), 1: ""), $select(whole: "number", 1: "null"))
		} else {
			do entry.%Set("value", +row.value, "number")
		}
		do result.%Push(entry)
	}
	quit result
}

ClassMethod Single(kpi As %String) As %DynamicObject [ Private ]
{
	set values = ..Value(kpi)
	quit $select(values.%Size(): values.%Get(0), 1: {"label": "kpi", "value": null})
}

ClassMethod All() As %DynamicObject
{
	set numbers = {}
	set numbers.onTime = ..Single("SinceFridaySupplierOnTime")
	set numbers.onPromise = ..Single("SinceFridaySupplierOnPromise")
	set numbers.unshippable = ..Single("SinceFridayUnshippableStock")
	set numbers.lateOrders = ..Single("SinceFridayLateOrders")
	set numbers.waitingOrders = ..Single("SinceFridayOrdersWaiting")
	set numbers.revenue = ..Single("SinceFridayRevenue")
	// Orders that have to leave today at the latest, and how many of them are ready.
	set today = ##class(SinceFriday.Clock).Today()
	&sql(SELECT COUNT(*), SUM(CASE WHEN state = 'Ready' THEN 1 ELSE 0 END) INTO :due, :ready FROM SinceFriday.OrderPlan WHERE committedShipDate <= :today)
	set numbers.dueNow = {"value": (+ready), "part": (+ready), "whole": (+due)}
	&sql(SELECT COUNT(*) INTO :ready FROM SinceFriday.OrderPlan WHERE state = 'Ready')
	&sql(SELECT COUNT(*) INTO :all FROM SinceFriday.OrderPlan)
	set numbers.packable = {"value": (+ready), "part": (+ready), "whole": (+all)}
	// SCO still has these as open and late, but everything on them has been shipped.
	set day = ##class(SinceFriday.Clock).TodayText()
	&sql(SELECT COUNT(*) INTO :empty FROM SC_Data.SalesOrder o WHERE o.orderStatus IN ('Open', 'PartialShip') AND o.committedShipDate < :day
		AND NOT EXISTS (SELECT 1 FROM SinceFriday.OrderPlan p WHERE p.orderUid = o.uid))
	do numbers.lateOrders.%Set("nothingToPack", +empty, "number")
	quit numbers
}

/// On-time share per supplier on both clocks, worst first.
ClassMethod Suppliers() As %DynamicArray
{
	set requested = ..Value("SinceFridaySupplierOnTime", "supplier"), promised = ..Value("SinceFridaySupplierOnPromise", "supplier")
	set iterator = promised.%GetIterator()
	while iterator.%GetNext(.index, .row) { set promise(row.label) = row }
	set iterator = requested.%GetIterator()
	while iterator.%GetNext(.index, .row) {
		set supplier = {"name": (row.label), "onTime": (row), "onPromise": ($get(promise(row.label)))}
		set order(row.value, row.label) = supplier
	}
	set result = [], value = ""
	for {
		set value = $order(order(value)) quit:value=""
		set name = ""
		for {
			set name = $order(order(value, name)) quit:name=""
			do result.%Push(order(value, name))
		}
	}
	quit result
}

}
