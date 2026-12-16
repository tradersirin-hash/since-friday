/// What the views for an external BI tool need from our rules, so that a report in Power BI shows
/// the same numbers as the page.
Class SinceFriday.BI.Functions [ Abstract, Final ]
{

/// The facts about a truck as JSON: where it is and what it would release.
ClassMethod Truck(uid As %String) As %String(MAXLEN="") [ SqlName = Truck, SqlProc ]
{
	set facts = ##class(SinceFriday.Facts).Truck(uid)
	do facts.%Set("askFirst", ..AskFirst(facts))
	quit facts.%ToJSON()
}

/// Whom to ask first. The same choice as in SinceFriday.Analysis.Truck.
ClassMethod AskFirst(facts As %DynamicObject) As %String [ Private ]
{
	if facts.situation = "near" quit "Look at the dock, then call "_facts.carrier
	quit "Call "_$select(facts.situation = "barely left": facts.supplier, 1: facts.carrier)
}

ClassMethod TruckState(estimatedArrival As %String, actualArrival As %String) As %String [ SqlName = TruckState, SqlProc ]
{
	quit ##class(SinceFriday.Rules).TruckState(estimatedArrival, actualArrival)
}

ClassMethod OnTime(actualArrival As %String, targetArrival As %String) As %String [ SqlName = OnTime, SqlProc ]
{
	quit ##class(SinceFriday.Rules).OnTime(actualArrival, targetArrival)
}

ClassMethod OrderState(orderStatus As %String, committedShipDate As %String) As %String [ SqlName = OrderState, SqlProc ]
{
	quit ##class(SinceFriday.Rules).OrderState(orderStatus, committedShipDate)
}

/// The working day before the business date.
ClassMethod PreviousWorkday() As %Date [ SqlName = PreviousWorkday, SqlProc ]
{
	quit ##class(SinceFriday.Clock).Previous(##class(SinceFriday.Clock).Today())
}

/// The business date, not the date of the system clock.
ClassMethod Today() As %Date [ SqlName = Today, SqlProc ]
{
	quit ##class(SinceFriday.Clock).Today()
}

}
