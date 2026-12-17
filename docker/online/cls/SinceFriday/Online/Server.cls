/// Since Friday as an online demo: one container, open to everybody, see docker/online/README.md.
/// The hosting platform calls Start after IRIS has started. After that this class runs as a task every
/// minute and brings Friday back when somebody changed something and everybody has left.
/// It is in the Docker image only, not in the IPM package.
Class SinceFriday.Online.Server Extends %SYS.Task.Definition
{

Parameter TaskName = "Since Friday: start again from Friday";

/// Minutes after the last change.
Parameter IDLE = 15;

ClassMethod Start() As %Status
{
	set status = $$$OK
	try {
		$$$ThrowOnError(..CloseAccounts())
		$$$ThrowOnError(..CloseServices())
		$$$ThrowOnError(..UseOnlinePages())
		$$$ThrowOnError(##class(SinceFriday.Config).Set("recordedUrl", "http://127.0.0.1:8080/v1/forecast"))
		// The task goes first: if the first day cannot be opened now, it tries again every minute.
		$$$ThrowOnError(..CreateTask())
		for i = 1:1:60 {
			if ##class(Ens.Director).IsProductionRunning() quit
			hang 1
		}
		do ..StartWeather()
		$$$ThrowOnError(..StartAgain())
	} catch error {
		set status = error.AsStatus()
	}
	write !, $select($$$ISOK(status): "Since Friday is online", 1: $system.Status.GetErrorText(status)), !
	quit status
}

Method OnTask() As %Status
{
	do ..StartWeather()
	if $get(^SinceFriday.Ready), '..IsLeft() quit $$$OK
	quit ..StartAgain()
}

/// Somebody changed something. The API says so before every request that is more than a question.
ClassMethod Changed()
{
	set ^SinceFriday.Online("changed") = $zdatetime($ztimestamp, -2)
}

ClassMethod IsLeft() As %Boolean
{
	set changed = $get(^SinceFriday.Online("changed"))
	quit (changed '= "") && ($zdatetime($ztimestamp, -2) - changed >= (..#IDLE * 60))
}

/// Friday 11 December again, with the rules as they were. Also behind the button of the visitors.
ClassMethod StartAgain() As %Status
{
	lock +^SinceFriday.Online:90 else  quit $$$ERROR($$$GeneralError, "Somebody is starting again already, try again in a minute")
	// A change that comes in from now on counts for the next time.
	kill ^SinceFriday.Online("changed")
	set status = ..DefaultRules()
	if $$$ISOK(status) set status = ##class(SinceFriday.Shift).Reset()
	if $$$ISOK(status) {
		set ^SinceFriday.Ready = 1
	} else {
		do ..Changed()
	}
	lock -^SinceFriday.Online
	quit status
}

ClassMethod DefaultRules() As %Status [ Private ]
{
	set status = $$$OK, iterator = ##class(SinceFriday.Config).Defaults().%GetIterator()
	while iterator.%GetNext(.index, .row) {
		if (row.%Get(0) = "recordedUrl") || (row.%Get(0) = "asOf") continue
		set status = ##class(SinceFriday.Config).Set(row.%Get(0), row.%Get(1))
		quit:$$$ISERR(status)
	}
	quit status
}

/// Nobody needs an account here, so nobody gets a password: all are random and never shown. Two
/// accounts stay enabled because IRIS itself works with them: its tasks and the production.
ClassMethod CloseAccounts() As %Status [ Private ]
{
	new $namespace
	set $namespace = "%SYS", status = $$$OK
	for name = "SuperUser", "Admin", "irisowner", "_SYSTEM", "_Ensemble" {
		continue:'##class(Security.Users).Exists(name)
		kill user
		set user("Password") = $system.Encryption.Base64Encode($system.Encryption.GenCryptRand(48)), user("ChangePassword") = 0
		if (name = "SuperUser") || (name = "Admin") set user("Enabled") = 0
		set status = ##class(Security.Users).Modify(name, .user)
		quit:$$$ISERR(status)
	}
	quit status
}

/// The web server signs in as CSPSystem, an account without roles, with the password of the image. So that
/// only this web server can do so, that way in is open from this container only. Nobody needs SQL from
/// outside here: Power BI is for your own copy.
ClassMethod CloseServices() As %Status [ Private ]
{
	new $namespace
	set $namespace = "%SYS"
	set gateway("ClientSystems") = "127.0.0.1"
	$$$QuitOnError(##class(Security.Services).Modify("%Service_WebGateway", .gateway))
	set sql("Enabled") = 0
	quit ##class(Security.Services).Modify("%Service_Bindings", .sql)
}

/// The same page and API, with a note for visitors and one rule switched off.
ClassMethod UseOnlinePages() As %Status [ Private ]
{
	new $namespace
	set $namespace = "%SYS"
	set page("DispatchClass") = "SinceFriday.Online.Web", api("DispatchClass") = "SinceFriday.Online.API"
	$$$QuitOnError(##class(Security.Applications).Modify("/sincefriday", .page))
	quit ##class(Security.Applications).Modify("/sincefriday/api", .api)
}

ClassMethod CreateTask() As %Status [ Private ]
{
	set name = ..#TaskName
	&sql(SELECT %ID INTO :id FROM %SYS.Task WHERE Name = :name)
	if SQLCODE = 0 quit $$$OK
	set task = ##class(%SYS.Task).%New()
	set task.Name = name, task.TaskClass = $classname(), task.NameSpace = $namespace
	// From today on, all day, every minute.
	set task.StartDate = +$horolog, task.TimePeriod = 0, task.TimePeriodEvery = 1, task.DailyFrequency = 1, task.DailyFrequencyTime = 0, task.DailyIncrement = 1
	quit task.%Save()
}

/// There is no second container for the recorded weather here, so it runs next to IRIS.
ClassMethod StartWeather() [ Private ]
{
	if ..WeatherAnswers() quit
	do $zf(-100, "/ASYNC /STDOUT=""/dev/null"" /STDERR=""/dev/null""", "python3", "/opt/sincefriday/weather/server.py")
	for i = 1:1:20 {
		hang 0.5
		if ..WeatherAnswers() quit
	}
}

ClassMethod WeatherAnswers() As %Boolean [ Private ]
{
	set request = ##class(%Net.HttpRequest).%New()
	set request.Server = "127.0.0.1", request.Port = 8080, request.Timeout = 3
	quit $$$ISOK(request.Get("/health")) && (request.HttpResponse.StatusCode = 200)
}

}
