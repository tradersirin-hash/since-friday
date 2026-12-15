/// The business date. Cubes, queries and the weather service ask this class and never the system
/// clock, so the same question gives the same answer on any day the reviewer runs it.
Class SinceFriday.Clock [ Abstract, Final ]
{

/// Today, as a $HOROLOG day number.
ClassMethod Today() As %Integer
{
	quit $zdateh(##class(SinceFriday.Config).Get("asOf"), 3)
}

/// Today as YYYY-MM-DD.
ClassMethod TodayText() As %String
{
	quit ##class(SinceFriday.Config).Get("asOf")
}

/// The working day before the given day. Sam works Monday to Friday.
ClassMethod Previous(day As %Integer) As %Integer
{
	do { set day = day - 1 } while '..IsWorkingDay(day)
	quit day
}

/// The working day after the given day.
ClassMethod Next(day As %Integer) As %Integer
{
	do { set day = day + 1 } while '..IsWorkingDay(day)
	quit day
}

ClassMethod IsWorkingDay(day As %Integer) As %Boolean
{
	// Day 0 was a Thursday, so 2 and 3 are Saturday and Sunday.
	quit ((day # 7) '= 2) && ((day # 7) '= 3)
}

/// "Friday", "Monday", …
ClassMethod DayName(day As %Integer) As %String
{
	quit $zdate(day, 12)
}

/// Calendar day of a timestamp such as "2026-12-11 09:00:00", or "" when there is none.
ClassMethod Day(timestamp As %String) As %Integer [ CodeMode = expression ]
{
$select(timestamp = "": "", 1: $zdateh($extract(timestamp, 1, 10), 3))
}

}
