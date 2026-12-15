/// Serves the page at /sincefriday/ from the folder in SinceFriday.Setup. A plain IRIS file
/// application would send the HTML as ISO-8859-1 and has no start page.
Class SinceFriday.Web Extends %CSP.REST
{

Parameter UseSession = 0;

XData UrlMap [ XMLNamespace = "http://www.intersystems.com/urlmap" ]
{
<Routes>
<Route Url="" Method="GET" Call="Start"/>
<Route Url="/" Method="GET" Call="Start"/>
<Route Url="/:file" Method="GET" Call="File"/>
</Routes>
}

/// Called when the web applications ask for a login. The one we inherit looks at the routes first,
/// is not allowed to before the login, and then forgets to ask the browser for a name and password.
ClassMethod Login(skipheader As %Boolean = 1) As %Status
{
	set %response.Language = "en", %response.OutputSessionToken = 0
	set %response.Status = ..#HTTP401UNAUTHORIZED
	do %response.SetHeader("WWW-Authenticate", "Basic realm=""Since Friday""")
	do %response.WriteHTTPHeader()
	quit $$$OK
}

ClassMethod Start() As %Status
{
	// Without the slash at the end the browser would look for the style sheet one level too high.
	if $extract(%request.CgiEnvs("REQUEST_URI"), *) '= "/" {
		set %response.Redirect = "/sincefriday/"
		quit $$$OK
	}
	quit ..File("index.html")
}

ClassMethod File(file As %String) As %Status
{
	set type = $case($zconvert($piece(file, ".", *), "L"), "html": "text/html", "css": "text/css", "js": "text/javascript", "json": "application/json", "png": "image/png", "svg": "image/svg+xml", : "")
	set path = ##class(SinceFriday.Setup).Folder("web")_file
	// One plain file name and nothing else, so no path can lead out of the folder.
	if (type = "") || (file '? 1AN.(1AN,1"-",1"_",1".")) || (file [ "..") || '##class(%File).Exists(path) {
		set %response.Status = "404 Not Found", %response.ContentType = "text/plain"
		write "Not found"
		quit $$$OK
	}
	set %response.ContentType = type
	if type '= "image/png" set %response.CharSet = "utf-8"
	do %response.SetHeader("Cache-Control", "no-cache")
	do %response.SetHeader("X-Content-Type-Options", "nosniff")
	set stream = ##class(%Stream.FileBinary).%New()
	$$$QuitOnError(stream.LinkToFile(path))
	// The files are UTF-8 already, so they must leave without another translation.
	set %response.NoCharSetConvert = 1
	quit stream.OutputToDevice()
}

}
