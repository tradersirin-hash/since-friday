/// The page of the online demo: the same files, with a note for visitors above the page.
Class SinceFriday.Online.Web Extends SinceFriday.Web
{

Parameter FOLDER = "/opt/sincefriday/docker/online/web/";

ClassMethod Start() As %Status
{
	$$$QuitOnError(..Read(##class(SinceFriday.Setup).Folder("web")_"index.html", .page))
	$$$QuitOnError(..Read(..#FOLDER_"note.html", .note))
	do ..Send("text/html", $replace(page, "<main ", note_"<main ", 1, 1))
	quit $$$OK
}

ClassMethod File(file As %String) As %Status
{
	if file = "index.html" quit ..Start()
	if file '= "online.js" quit ##super(file)
	$$$QuitOnError(..Read(..#FOLDER_file, .script))
	do ..Send("text/javascript", script)
	quit $$$OK
}

ClassMethod Read(path As %String, Output text As %String) As %Status [ Private ]
{
	set file = ##class(%Stream.FileBinary).%New()
	$$$QuitOnError(file.LinkToFile(path))
	set text = file.Read(1000000)
	quit $$$OK
}

/// The files are UTF-8 already, so they must leave without another translation.
ClassMethod Send(type As %String, text As %String) [ Private ]
{
	set %response.ContentType = type, %response.CharSet = "utf-8", %response.NoCharSetConvert = 1
	do %response.SetHeader("Cache-Control", "no-cache")
	do %response.SetHeader("X-Content-Type-Options", "nosniff")
	write text
}

}
