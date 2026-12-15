/// SCO issues in the words of the warehouse, and what changed between two working days.
Class SinceFriday.Issues [ Abstract, Final ]
{

/// Issues raised by our KPIs. which: open, or all.
ClassMethod List(which As %String = "open") As %DynamicArray
{
	set result = [], kpis = $listfromstring(##class(SinceFriday.Shift).#ISSUEKPIS)
	set statement = ##class(%SQL.Statement).%New()
	$$$ThrowOnError(statement.%Prepare("SELECT %ID, uid FROM SC_Data.Issue WHERE triggerType = 'KPI' AND triggerObjectId %INLIST ?"_$select(which = "open": " AND status <> 'closed'", 1: "")_" ORDER BY %ID"))
	set rows = statement.%Execute(kpis)
	while rows.%Next() { do result.%Push(..Describe(rows.%Get("ID"))) }
	quit result
}

/// What an issue is about: the same truck, lot or damp spell has the same key on every day.
ClassMethod Key(issue As %DynamicObject) As %String
{
	quit issue.kpi_"|"_issue.facts.uid
}

/// One issue with the facts about its truck, lot or spell and the options of its analysis.
ClassMethod Describe(id As %Integer) As %DynamicObject
{
	set issue = ##class(SC.Data.Issue).%OpenId(id)
	set row = {"uid": (issue.uid), "kpi": (issue.triggerObjectId), "type": (issue.impactedObjectType), "status": (issue.status)}
	do row.%Set("severity", issue.severity, "number")
	set row.openedAt = issue.recordCreatedTime, row.closedAt = ..ClosedAt(issue), row.resolution = issue.resolutionType, row.note = issue.resolutionNote
	set row.facts = ##class(SinceFriday.Facts).About(issue.impactedObjectType, issue.impactedObjectId)
	do ..Phrase(row)
	// A closed issue keeps the words it had while it was open.
	if issue.status = "closed", issue.issueData '= "" set row.title = issue.description, row.detail = issue.issueData
	set row.analysis = ..Analysis(id)
	quit row
}

/// When SCO closes an issue by itself it leaves closeTime empty, so the last update has to do.
ClassMethod ClosedAt(issue As SC.Data.Issue) As %String
{
	if issue.status '= "closed" quit ""
	quit $select(issue.closeTime '= "": issue.closeTime, 1: issue.lastUpdatedTime)
}

/// SCO gives every issue of a KPI the same description. Write what each one is about instead, so it
/// also reads well in SCO's own screens and API.
ClassMethod Title()
{
	set iterator = ..List("open").%GetIterator()
	while iterator.%GetNext(.index, .row) {
		set uid = row.uid, title = $extract(row.title, 1, 128), detail = $extract(row.detail, 1, 512)
		&sql(UPDATE SC_Data.Issue SET description = :title, issueData = :detail WHERE uid = :uid AND (description <> :title OR issueData IS NULL OR issueData <> :detail))
		if SQLCODE < 0 $$$ThrowStatus($$$ERROR($$$SQLError, SQLCODE, $get(%msg)))
	}
}

/// Title, one line of detail and a weight for the order on the page.
ClassMethod Phrase(row As %DynamicObject)
{
	set facts = row.facts, weight = 0
	if row.type = "SupplyShipment" {
		if 'facts.%IsDefined("load") set row.title = "Truck "_facts.ref quit
		set first = facts.load.%Get(0)
		do row.%Set("bookable", facts.state '= "Delivered", "boolean")
		set row.title = "Truck with "_##class(SinceFriday.Facts).Count(first.quantity)_" x "_first.name_" is missing"
		set row.detail = facts.supplier_", due "_facts.dueName_$select(facts.%IsDefined("kmLeft"): ", last seen "_##class(SinceFriday.Facts).Count(facts.kmLeft)_" km away", 1: "")
		set weight = 1000 + (facts.releasedDueSoon * 10) - $select(facts.%IsDefined("kmLeft"): facts.kmLeft / 10, 1: 100)
	} elseif row.type = "ProductInventory" {
		if 'facts.%IsDefined("name") set row.title = "Lot "_facts.ref quit
		if facts.situation = "too late" {
			set row.title = ##class(SinceFriday.Facts).Count(facts.quantity)_" x "_facts.name_": too old to ship"
			set weight = 200
		} else {
			set row.title = ##class(SinceFriday.Facts).Count(facts.quantity)_" x "_facts.name_": last day to ship"
			set weight = 800 + facts.orders
		}
		set row.detail = "Bin "_facts.bin_", expires "_facts.expiresName_", "_##class(SinceFriday.Facts).Plural(facts.daysLeft, "day")_" left"
	} elseif row.type = "DampSpell" {
		if 'facts.%IsDefined("startName") set row.title = "Damp spell" quit
		set row.title = $select(facts.situation = "now": "Damp air in the warehouse since ", 1: "Damp air comes in on ")_facts.startName
		set row.detail = ##class(SinceFriday.Facts).Plural(facts.hours, "hour")_", up to "_facts.peak_"% near the dock; "_##class(SinceFriday.Facts).Plural(facts.lotCount, "lot")_" in the way"
		set weight = 900 + $select(facts.situation = "now": 100, 1: 0)
	}
	do row.%Set("weight", $number(weight, 1), "number")
}

/// The newest finished analysis of an issue.
ClassMethod Analysis(issueId As %Integer) As %DynamicObject
{
	set id = ""
	&sql(SELECT TOP 1 %ID INTO :id FROM SC_Core_Data_Internal.IssueAnalysis WHERE issueId = :issueId ORDER BY runSequence DESC)
	if SQLCODE '= 0 quit {"status": "not started", "options": []}
	set analysis = ##class(SC.Core.Data.Internal.IssueAnalysis).%OpenId(id)
	set result = {"status": (analysis.status), "process": (analysis.processName), "cause": (analysis.rootCauseAnalysis), "impact": (analysis.impactAnalysis), "recommendation": (analysis.recommendation), "options": []}
	for i = 1:1:analysis.scenarios.Count() {
		set option = analysis.scenarios.GetAt(i)
		do result.options.%Push({"number": (+option.optionNumber), "name": (option.optionName), "description": (option.description), "recommended": (''option.recommended), "cost": (+option.costImpact), "hours": (+option.timeImpact)})
	}
	quit result
}

/// What changed since the last working day Sam was here: new, worse, still open, cleared today (SCO
/// closed it because it no longer holds) and done today (somebody closed it).
ClassMethod Changes() As %DynamicObject
{
	set today = ##class(SinceFriday.Clock).Today(), shift = ##class(SinceFriday.Shift).%OpenId(today)
	set previous = $select($isobject(shift): shift.previous, 1: ""), opened = $select($isobject(shift): shift.openedAt, 1: "")
	set before = ##class(SinceFriday.Shift).Remembered(previous)
	set result = {"since": ($select(previous = "": "", 1: $zdate(previous, 3))), "sinceName": ($select(previous = "": "", 1: ##class(SinceFriday.Clock).DayName(previous))), "new": [], "worse": [], "open": [], "cleared": [], "done": []}

	set iterator = ..List("all").%GetIterator()
	while iterator.%GetNext(.index, .issue) {
		set old = before.%Get(..Key(issue)), known = $isobject(old)
		if issue.status = "closed" {
			// Closed on an earlier day: no news.
			continue:opened]issue.closedAt
			if issue.resolution = "noLongerValid" {
				set issue.why = ..WhyCleared(issue)
				do result.cleared.%Push(issue)
			} else {
				do result.done.%Push(issue)
			}
			continue
		}
		if previous = "" { do result.open.%Push(issue) continue }
		if 'known { do result.new.%Push(issue) continue }
		set why = ..Worse(old.facts, issue.facts)
		if why '= "" { set issue.why = why do result.worse.%Push(issue) } else { do result.open.%Push(issue) }
	}
	for list = "new", "worse", "open", "cleared", "done" { do result.%Set(list, ..Sorted(result.%Get(list))) }
	quit result
}

/// Why SCO closed an issue by itself.
ClassMethod WhyCleared(issue As %DynamicObject) As %String
{
	if issue.type = "SupplyShipment" quit $select(issue.facts.state = "Delivered": "Booked in.", 1: "Still on the road, but no order due soon waits for it any more.")
	if issue.type = "DampSpell" quit $select(issue.facts.state = "Withdrawn": "The new forecast no longer shows it.", 1: "It is over.")
	quit "The lot is expired or gone from the shelf."
}

/// Why an issue is worse than it was, or "".
ClassMethod Worse(old As %DynamicObject, now As %DynamicObject) As %String
{
	if now.%IsDefined("orders"), old.situation '= "too late", now.situation = "too late" {
		quit $select(old.orders > 0: old.orders_" orders could still use it on "_..LastDay()_". Now they need a fresh lot.", 1: "It could still ship on "_..LastDay()_".")
	}
	if now.%IsDefined("releasedDueSoon"), now.releasedDueSoon > old.releasedDueSoon {
		quit now.releasedDueSoon_" orders due within a week wait for it, "_(now.releasedDueSoon - old.releasedDueSoon)_" more than on "_..LastDay()_"."
	}
	if now.%IsDefined("peak"), old.situation = "coming", now.situation = "now" quit "It was a forecast on "_..LastDay()_". Now it is here."
	quit ""
}

ClassMethod LastDay() As %String [ Private ]
{
	set shift = ##class(SinceFriday.Shift).%OpenId(##class(SinceFriday.Clock).Today())
	quit ##class(SinceFriday.Clock).DayName(shift.previous)
}

/// Heaviest first.
ClassMethod Sorted(list As %DynamicArray) As %DynamicArray
{
	set iterator = list.%GetIterator()
	while iterator.%GetNext(.index, .row) { set order(-row.weight, index) = row }
	set result = [], weight = ""
	for {
		set weight = $order(order(weight)) quit:weight=""
		set index = ""
		for {
			set index = $order(order(weight, index)) quit:index=""
			do result.%Push(order(weight, index))
		}
	}
	quit result
}

/// The numbers of the dashboard, from the Business KPIs.
ClassMethod Numbers() As %DynamicObject
{
	quit ##class(SinceFriday.Numbers).All()
}

/// Close an issue with a note, the way SCO's own service does it.
ClassMethod Close(uid As %String, note As %String) As %Status
{
	set issue = ##class(SC.Core.Util.ScObjectUtil).getObjectByUid("Issue", uid)
	if '$isobject(issue) quit $$$ERROR($$$GeneralError, "There is no issue "_uid)
	if issue.status = "closed" quit $$$ERROR($$$GeneralError, "This issue is closed already")
	if $zstrip(note, "<>W") = "" quit $$$ERROR($$$GeneralError, "Write one line about what you did")
	quit ##class(SC.Core.API.KPI.IssueApiImpl).closeIssueWithComment(issue, $extract(note, 1, 512))
}

}
