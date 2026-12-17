/// The API of the online demo: remembers when somebody changed something, and keeps the recorded weather.
Class SinceFriday.Online.API Extends SinceFriday.API
{

ClassMethod OnPreDispatch(pUrl As %String, pMethod As %String, ByRef pContinue As %Boolean) As %Status
{
	set status = ##super(pUrl, pMethod, .pContinue)
	if 'pContinue || (pMethod = "GET") quit status
	// Visitors must not make this server call another one.
	if $zconvert(pUrl, "L") [ "weathersource" {
		set pContinue = 0
		quit ..Fail(400, "The online demo always uses the recorded weather. Your own copy can use the live one.")
	}
	do ##class(SinceFriday.Online.Server).Changed()
	quit status
}

/// The next visitor wants the usual rules as well, not only Friday.
ClassMethod Reset() As %Status
{
	quit ..Done(##class(SinceFriday.Online.Server).StartAgain(), {"day": (##class(SinceFriday.Config).Default("asOf"))})
}

}
