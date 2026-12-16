/// The rules that decide about money and shelf life, at their edges, and who gets in.
/// do ##class(SinceFriday.Tests.Rules).Run()
Class SinceFriday.Tests.Rules Extends %UnitTest.TestCase
{

/// Day 0, 20, 21 and 22 before the expiry date, with both readings of the 21st day.
Method TestLotMayShip()
{
	set today = $zdateh("2026-12-11", 3)
	for row = "2026-12-10,0,0", "2026-12-11,0,0", "2026-12-31,0,0", "2027-01-01,0,1", "2027-01-02,1,1" {
		set expires = $piece(row, ",")_" 23:59:59"
		do $$$AssertEquals(##class(SinceFriday.Rules).CanShip(expires, today, 21, "skip"), $piece(row, ",", 2), expires_" skip")
		do $$$AssertEquals(##class(SinceFriday.Rules).CanShip(expires, today, 21, "ship"), $piece(row, ",", 3), expires_" ship")
	}
	do $$$AssertEquals(##class(SinceFriday.Rules).CanShip("", today, 21, "skip"), 1, "A lot without an expiry date always ships")
}

/// The hour does not count: a delivery in the evening of the target day is on time.
Method TestOnTime()
{
	set rules = "SinceFriday.Rules"
	do $$$AssertEquals($classmethod(rules, "OnTime", "2026-12-11 23:00:00", "2026-12-11 09:00:00"), "On time")
	do $$$AssertEquals($classmethod(rules, "OnTime", "2026-12-12 00:10:00", "2026-12-11 09:00:00"), "Late")
	do $$$AssertEquals($classmethod(rules, "OnTime", "2026-12-01 00:00:00", "2026-12-11 09:00:00"), "On time")
	do $$$AssertEquals($classmethod(rules, "OnTime", "", "2026-12-11 09:00:00"), "Not delivered")
}

Method TestWorkingDays()
{
	set friday = $zdateh("2026-12-11", 3), monday = $zdateh("2026-12-14", 3)
	do $$$AssertEquals(##class(SinceFriday.Clock).Next(friday), monday, "Monday follows Friday")
	do $$$AssertEquals(##class(SinceFriday.Clock).Previous(monday), friday, "Friday goes before Monday")
	do $$$AssertEquals(##class(SinceFriday.Clock).IsWorkingDay(friday + 1), 0, "Saturday is free")
}

/// IRIS ignores a misspelled application property silently, so look at what it has stored.
Method TestLogin()
{
	for login = 1, 0 {
		do $$$AssertStatusOK(##class(SinceFriday.Setup).CreateWebApplications(login))
		for name = "/sincefriday", "/sincefriday/api" {
			do $$$AssertEquals(..Authentication(name), $select(login: 32, 1: 64), name_" with login = "_login)
		}
	}
}

ClassMethod Authentication(name As %String) As %Integer
{
	new $namespace
	set $namespace = "%SYS"
	do ##class(Security.Applications).Get(name, .application)
	quit application("AutheEnabled")
}

/// The views for Power BI say the same as the page: who is on time, how many trucks are missing, in
/// which order to ask for them and whom to ask first.
Method TestViewsForPowerBI()
{
	set iterator = ##class(SinceFriday.Numbers).Suppliers().%GetIterator()
	while iterator.%GetNext(.index, .supplier) {
		set name = supplier.name
		&sql(SELECT COUNT(*), SUM(CASE WHEN onRequest = 'On time' THEN 1 ELSE 0 END), SUM(CASE WHEN onPromise = 'On time' THEN 1 ELSE 0 END)
			INTO :delivered, :onRequest, :onPromise FROM SinceFriday_BI.Truck WHERE supplier = :name AND state = 'Delivered')
		do $$$AssertEquals(onRequest_" and "_onPromise_" of "_delivered, supplier.onTime.part_" and "_supplier.onPromise.part_" of "_supplier.onTime.whole, name)
	}
	set clock = "SinceFriday.Clock", today = $classmethod(clock, "Today")
	set trucks = ##class(SinceFriday.Handover).Trucks(today, $classmethod(clock, "Next", today), $classmethod(clock, "Previous", today))
	&sql(SELECT COUNT(*), SUM(dueWhileAway) INTO :overdue, :whileAway FROM SinceFriday_BI.OverdueTruck)
	do $$$AssertEquals(overdue_", "_whileAway, trucks.overdue_", "_trucks.dueWhileAway, "Trucks without a receipt")

	set iterator = ##class(SinceFriday.Issues).List("open").%GetIterator()
	while iterator.%GetNext(.index, .issue) { if issue.type = "SupplyShipment" set order(-issue.weight, issue.facts.uid) = issue }
	set rows = ##class(%SQL.Statement).%ExecDirect(, "SELECT truckId, callOrder, askFirst FROM SinceFriday_BI.Report WHERE callOrder IS NOT NULL")
	while rows.%Next() { set call(rows.truckId) = rows.callOrder, ask(rows.truckId) = rows.askFirst }
	set (weight, count) = ""
	for { set weight = $order(order(weight)) quit:weight=""  set truck = "" for { set truck = $order(order(weight, truck)) quit:truck=""
		set count = count + 1, issue = order(weight, truck), first = issue.analysis.options.%Get(0)
		do $$$AssertEquals($get(call(truck)), count, issue.title_" is number "_count)
		do $$$AssertTrue(first.recommended && ($get(ask(truck)) [ $piece(first.name, " first")), $get(ask(truck))_": "_first.name)
	} }
	do $$$AssertTrue(count > 0, "There are trucks that orders wait for")
}

/// SCO marks an analysis as failed when a second request for it arrives, even a finished one. Every
/// analysis gets one request from us; SCO's own timer can add one.
Method TestOneRequestPerAnalysis()
{
	&sql(SELECT MAX(%ID) INTO :last FROM Ens.MessageHeader)
	do $$$AssertStatusOK(##class(SinceFriday.Shift).Refresh())
	&sql(SELECT COUNT(*) INTO :open FROM SC_Data.Issue WHERE triggerType = 'KPI' AND triggerObjectId %STARTSWITH 'SinceFriday' AND status = 'open')
	&sql(SELECT COUNT(*) INTO :asked FROM Ens.MessageHeader WHERE %ID > :last AND TargetConfigName = 'Run Issue Analysis' AND SourceConfigName = 'Queue Issue Analysis')
	do $$$AssertTrue((open > 0) && (asked >= open) && (asked <= (open + 2)), asked_" requests for "_open_" open issues")
	do $$$AssertEquals(..NotCompleted(), 0, "Every issue has advice when the page is back")
}

/// Break a finished analysis the way SCO does, then see that the issue gets its advice back.
Method TestFailedAnalysisRunsAgain()
{
	&sql(SELECT TOP 1 a.issueId INTO :issue FROM SC_Core_Data_Internal.IssueAnalysis a JOIN SC_Data.Issue i ON i.%ID = a.issueId
		WHERE i.triggerObjectId = 'SinceFridayTruckMissing' AND i.status = 'open' AND a.status = 'completed')
	set request = ##class(SC.Core.BP.Message.RunIssueAnalysisRequest).%New(), request.issueId = issue
	do $$$AssertStatusOK(##class(Ens.Director).CreateBusinessService("Queue Issue Analysis", .service))
	do $$$AssertStatusOK(service.SendRequestAsync("Run Issue Analysis", request))
	for i = 1:1:100 { quit:..NotCompleted()  hang 0.1 }
	do $$$LogMessage("SCO after a second request: "_##class(SinceFriday.Issues).Analysis(issue).status)
	do $$$AssertStatusOK(##class(SinceFriday.Shift).StartAnalyses())
	do $$$AssertEquals(##class(SinceFriday.Issues).Analysis(issue).status, "completed", "The issue has advice again")
}

/// Open issues without finished advice.
ClassMethod NotCompleted() As %Integer
{
	set count = 0, iterator = ##class(SinceFriday.Issues).List("open").%GetIterator()
	while iterator.%GetNext(.index, .issue) { if issue.analysis.status '= "completed" set count = count + 1 }
	quit count
}

/// The errors in the event log of the production, for a test run that nobody can look into.
ClassMethod Errors()
{
	set rows = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 60 TimeLogged, ConfigName, SessionId, Text FROM Ens_Util.Log WHERE Type = 2 ORDER BY ID DESC")
	write !, "Errors in the event log, newest first:"
	while rows.%Next() { write !, rows.TimeLogged, " ", rows.ConfigName, " [", rows.SessionId, "] ", $extract($translate(rows.Text, $char(13, 10), "  "), 1, 400) }
	set rows = ##class(%SQL.Statement).%ExecDirect(, "SELECT a.%ID AS id, i.description, a.status, a.statusMessage FROM SC_Core_Data_Internal.IssueAnalysis a LEFT JOIN SC_Data.Issue i ON i.%ID = a.issueId WHERE a.status <> 'completed'")
	write !, "Analyses that are not completed:"
	while rows.%Next() { write !, rows.id, " ", rows.description, ": ", rows.status, " ", rows.statusMessage }
	write !
}

ClassMethod Run() As %Boolean
{
	// The classes are loaded already; the manager only wants a folder that exists.
	set root = $get(^UnitTestRoot), ^UnitTestRoot = $system.Util.ManagerDirectory()
	do ##class(%UnitTest.Manager).RunTest(":"_$classname(), "/noload/norecursive/nodelete/nodisplay")
	set ^UnitTestRoot = root
	set (all, passed) = 0
	&sql(SELECT COUNT(*), SUM(Status) INTO :all, :passed FROM %UnitTest_Result.TestMethod
		WHERE TestCase->TestSuite->TestInstance = (SELECT MAX(ID) FROM %UnitTest_Result.TestInstance))
	write !, "Rules: ", +passed, " of ", +all, " tests passed", !
	quit (all > 0) && (all = passed)
}

}
