/// Asks the browser for a user name and password when the web applications want a login. IRIS does
/// not let anybody read our own database before the login, so this one method lives in the system
/// database, where %Z classes go by themselves. Without it the answer is an empty page: the Login of
/// %CSP.REST looks at our routes first, is not allowed to, and then leaves out the question.
Class %ZSinceFriday.REST Extends %CSP.REST [ Abstract ]
{

ClassMethod Login(skipheader As %Boolean = 1) As %Status
{
	set %response.Language = "en", %response.OutputSessionToken = 0
	set %response.Status = ..#HTTP401UNAUTHORIZED
	do %response.SetHeader("WWW-Authenticate", "Basic realm=""Since Friday""")
	do %response.WriteHTTPHeader()
	quit $$$OK
}

}
