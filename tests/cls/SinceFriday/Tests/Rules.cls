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
