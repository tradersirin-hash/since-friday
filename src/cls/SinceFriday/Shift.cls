/// One working day as Sam saw it. MoveTo opens a day: it moves the business date, works everything
/// out again and lets SCO open and close issues. Comparing two days gives the change between them.
Class SinceFriday.Shift Extends %Persistent [ Final ]
{

Property day As %Date [ Required ];

/// Day that was open before this one.
Property previous As %Date;

/// UTC
Property openedAt As %TimeStamp;

/// JSON object: what the issue is about (SinceFriday.Issues.Key) → what it said when the day was left.
Property issues As %Stream.GlobalCharacter;

/// JSON: the headline numbers when the day was left.
Property numbers As %Stream.GlobalCharacter;

Index dayIndex On day [ IdKey, Unique ];

/// KPIs that raise issues.
Parameter ISSUEKPIS = "SinceFridayTruckMissing,SinceFridayLotCrossing,SinceFridayDampSpell";

/// Open the given day (YYYY-MM-DD). Opening the current day again refreshes it, an earlier day
/// forgets what was done after it.
ClassMethod MoveTo(date As %String) As %Status
{
	set status = ..Begin() quit:$$$ISERR(status) status
	try {
		set from = ##class(SinceFriday.Clock).Today(), to = $zdateh(date, 3, , , , , , , "")
		if to = "" $$$ThrowStatus($$$ERROR($$$GeneralError, "Not a date: "_date))
		if '##class(SinceFriday.Clock).IsWorkingDay(to) $$$ThrowStatus($$$ERROR($$$GeneralError, "Sam is off on "_##class(SinceFriday.Clock).DayName(to)))
		if from < to do ..Leave(from)
		if from > to do ..Rewind(to)

		$$$ThrowOnError(##class(SinceFriday.Config).Set("asOf", date))
		set shift = ..%OpenId(to)
		if '$isobject(shift) set shift = ..%New(), shift.day = to
		if from < to set shift.previous = from
		if from > to set shift.previous = ..LastBefore(to)
		if (to '= from) || (shift.openedAt = "") set shift.openedAt = $zdatetime($ztimestamp, 3)
		$$$ThrowOnError(shift.%Save())
		// Without weather the rest of the page still works; Weather.Status keeps the reason.
		do ##class(SinceFriday.Weather.Service).Now()
		$$$ThrowOnError(..Recalculate())
	} catch error {
		set status = error.AsStatus()
	}
	do ..End()
	quit status
}

/// Work everything out again for the same day, after a truck was booked in or a setting changed.
ClassMethod Refresh() As %Status
{
	set status = ..Begin() quit:$$$ISERR(status) status
	try {
		set status = ..Recalculate()
	} catch error {
		set status = error.AsStatus()
	}
	do ..End()
	quit status
}

/// Nobody else may work on the issues while the cubes are rebuilt. SCO's own task compares KPIs and
/// issues every minute; on a half-built cube it would close issues that are still valid, and SCO
/// never raises a closed issue again (intersystems-community/sco-bug-reports, 9 and 19).
ClassMethod Begin() As %Status [ Private ]
{
	lock +^SinceFriday.Busy:90 else  quit $$$ERROR($$$GeneralError, "Another refresh is running, try again in a minute")
	set status = ..PauseMasterTask()
	if $$$ISERR(status) lock -^SinceFriday.Busy
	quit status
}

/// Suspend SCO's minute task and wait for a run that is going on.
ClassMethod PauseMasterTask() As %Status
{
	set task = ..MasterTask()
	if task = "" quit $$$OK
	// Suspend waits ten seconds at most for a run that is going on, so ask again.
	for i = 1:1:9 {
		set status = ##class(%SYS.Task).Suspend(task, 1)
		if $$$ISOK(status) quit
	}
	if $$$ISERR(status) quit status
	for i = 1:1:150 {
		set running = ""
		&sql(SELECT RunningJobNumber INTO :running FROM %SYS.Task WHERE %ID = :task)
		quit:(running = "")||(running = 0)
		hang 0.2
	}
	quit $$$OK
}

ClassMethod ResumeMasterTask()
{
	set task = ..MasterTask()
	if task '= "" do ##class(%SYS.Task).Resume(task)
}

ClassMethod End() [ Private ]
{
	do ..ResumeMasterTask()
	lock -^SinceFriday.Busy
}

ClassMethod MasterTask() As %Integer [ Private ]
{
	set namespace = $namespace
	&sql(SELECT %ID INTO :id FROM %SYS.Task WHERE TaskClass = 'SC.Tasks.MasterTask' AND NameSpace = :namespace)
	quit $select(SQLCODE = 0: id, 1: "")
}

ClassMethod Recalculate() As %Status [ Private ]
{
	set status = ##class(SinceFriday.Plan).Rebuild()
	if $$$ISOK(status) set status = ##class(SinceFriday.Analytics).BuildCubes()
	if $$$ISOK(status) set status = ..UpdateIssues()
	quit status
}

/// Let SCO compare its KPIs with the data: new records get an issue, records that no longer match
/// have theirs closed with resolution noLongerValid. Every open issue gets a fresh analysis: advice
/// from Friday, such as "ship it today", is wrong on Monday.
ClassMethod UpdateIssues() As %Status
{
	for i = 1:1:$length(..#ISSUEKPIS, ",") {
		set definition = ##class(SC.Core.API.KPI.KpiApiImpl).GetKpiDefinitionByName($piece(..#ISSUEKPIS, ",", i))
		set status = ##class(SC.Core.Util.KpiIssueUtil).updateIssuesForKpi(definition, .total, .new, .existing, .closed)
		if $$$ISERR(status) quit
	}
	if $$$ISERR(status) quit status
	do ##class(SinceFriday.Issues).Title()
	$$$QuitOnError(##class(SC.Core.Tasks.AnalyzeAllNewIssues).%New().OnTask())
	$$$QuitOnError(..AnalyseAgain())
	quit ..StartAnalyses()
}

/// A new analysis for every open issue of ours that already has a finished one.
ClassMethod AnalyseAgain() As %Status [ Private ]
{
	set status = $$$OK, kpis = $listfromstring(..#ISSUEKPIS)
	&sql(DECLARE analysed CURSOR FOR
		SELECT i.uid, k.analysisService INTO :uid, :process
		FROM SC_Data.Issue i JOIN SC_Core_Analytics_KPI.KpiDefinition k ON k.name = i.triggerObjectId
		WHERE i.triggerType = 'KPI' AND i.triggerObjectId %INLIST :kpis AND i.status = 'open'
		AND NOT EXISTS (SELECT 1 FROM SC_Core_Data_Internal.IssueAnalysis a WHERE a.issueId = i.%ID AND a.status = 'created'))
	&sql(OPEN analysed)
	for {
		&sql(FETCH analysed)
		quit:SQLCODE
		set again(uid) = process
	}
	&sql(CLOSE analysed)
	set uid = ""
	for {
		set uid = $order(again(uid), 1, process) quit:uid=""
		// The implementation of POST /api/SC/scbi/v1/runissueanalysis/{uid}.
		set answer = ##class(SC.Core.API.KPI.IssueApiImpl).RunIssueAnalysis(uid, {"processName": (process)}, .code)
		if code >= 400 set status = $$$ERROR($$$GeneralError, "SCO did not start the analysis of issue "_uid_": "_$select($isobject(answer): answer.%ToJSON(), 1: code)) quit
	}
	quit status
}

/// SCO's production starts one waiting analysis every 30 seconds. Ask for the next one until none waits.
ClassMethod StartAnalyses() As %Status
{
	if '##class(Ens.Director).IsProductionRunning() quit $$$OK
	set status = ##class(Ens.Director).CreateBusinessService("Queue Issue Analysis", .service)
	if $$$ISERR(status) quit status
	for i = 1:1:200 {
		&sql(SELECT COUNT(*) INTO :waiting FROM SC_Core_Data_Internal.IssueAnalysis WHERE status = 'created')
		quit:waiting=0
		set status = service.ProcessInput(##class(Ens.StringContainer).%New("next"))
		quit:$$$ISERR(status)
	}
	quit status
}

/// Remember the day as it is now, before the business date moves on.
ClassMethod Leave(day As %Integer)
{
	set shift = ..%OpenId(day)
	if '$isobject(shift) set shift = ..%New(), shift.day = day, shift.openedAt = $zdatetime($ztimestamp, 3)
	set issues = {}
	set iterator = ##class(SinceFriday.Issues).List("open").%GetIterator()
	while iterator.%GetNext(.index, .issue) { do issues.%Set(##class(SinceFriday.Issues).Key(issue), issue) }
	do shift.issues.Clear(), issues.%ToJSON(shift.issues)
	do shift.numbers.Clear(), ##class(SinceFriday.Issues).Numbers().%ToJSON(shift.numbers)
	$$$ThrowOnError(shift.%Save())
}

/// The issues as they were when the given day was left, by issue uid.
ClassMethod Remembered(day As %Integer) As %DynamicObject
{
	if day = "" quit {}
	set shift = ..%OpenId(day)
	if '$isobject(shift) || (shift.issues.Size = 0) quit {}
	quit ##class(%DynamicAbstractObject).%FromJSON(shift.issues)
}

/// Back to the first day, as after the installation: our issues, spells and shifts are deleted.
/// SCO never raises a second issue for a record whose issue was closed, so a replay needs this.
ClassMethod Reset() As %Status
{
	set status = ..Begin() quit:$$$ISERR(status) status
	try {
		do ..Rewind(0)
		&sql(DELETE FROM SC_Data.DampSpell)
		&sql(DELETE FROM SC_Data.HumidityReading)
		$$$ThrowOnError(##class(SinceFriday.Config).Set("asOf", ##class(SinceFriday.Config).Default("asOf")))
	} catch error {
		set status = error.AsStatus()
	}
	do ..End()
	if $$$ISERR(status) quit status
	quit ..MoveTo(##class(SinceFriday.Clock).TodayText())
}

/// Forget everything after the given day. SCO never opens a second issue for a record whose issue it
/// closed, so our issues are deleted, not closed; opening the day raises those that belong to it.
ClassMethod Rewind(day As %Integer) [ Private ]
{
	set kpis = $listfromstring(..#ISSUEKPIS)
	&sql(DECLARE ours CURSOR FOR SELECT %ID INTO :id FROM SC_Data.Issue WHERE triggerType = 'KPI' AND triggerObjectId %INLIST :kpis)
	&sql(OPEN ours)
	for {
		&sql(FETCH ours)
		quit:SQLCODE
		set ids(id) = ""
	}
	&sql(CLOSE ours)
	set id = ""
	for {
		set id = $order(ids(id)) quit:id=""
		&sql(DELETE FROM SC_Core_Data_Internal.IssueAnalysis WHERE issueId = :id)
		&sql(DELETE FROM SC_Data.Issue WHERE %ID = :id)
	}
	&sql(DELETE FROM SinceFriday.Shift WHERE day >= :day)
	do ##class(SinceFriday.Dock).Undo(day)
}

ClassMethod LastBefore(day As %Integer) As %Integer [ Private ]
{
	&sql(SELECT MAX(day) INTO :last FROM SinceFriday.Shift WHERE day < :day)
	quit $get(last)
}

}
