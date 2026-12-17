/// REST API of Since Friday, at /sincefriday/api. Described in web/openapi.json.
Class SinceFriday.API Extends %ZSinceFriday.REST
{

Parameter CHARSET = "utf-8";

Parameter CONTENTTYPE = "application/json";

/// Bodies come in as bytes: an XML document names its encoding itself. Text reads all others as UTF-8.
Parameter CONVERTINPUTSTREAM = 0;

Parameter HandleCorsRequest = 0;

/// Every answer depends on the business date.
Parameter NOCACHE = 1;

XData UrlMap [ XMLNamespace = "http://www.intersystems.com/urlmap" ]
{
<Routes>
<Route Url="/v1/lots/next" Method="GET" Call="NextLot"/>
<Route Url="/v1/handover" Method="GET" Call="GetHandover"/>
<Route Url="/v1/handover.pdf" Method="GET" Call="PrintHandover"/>
<Route Url="/v1/dashboards" Method="GET" Call="GetDashboards"/>
<Route Url="/v1/dashboards.pdf" Method="GET" Call="PrintDashboards"/>
<Route Url="/v1/suppliers" Method="GET" Call="GetSuppliers"/>
<Route Url="/v1/orders" Method="GET" Call="GetOrders"/>
<Route Url="/v1/issues" Method="GET" Call="GetIssues"/>
<Route Url="/v1/issues/:uid/close" Method="POST" Call="CloseIssue"/>
<Route Url="/v1/trucks/:uid/receipt" Method="POST" Call="ReceiveTruck"/>
<Route Url="/v1/trucks/:uid/receipt" Method="GET" Call="GetReceipt"/>
<Route Url="/v1/despatch-advices" Method="POST" Call="AnnounceTruck"/>
<Route Url="/v1/despatch-advices/sample" Method="GET" Call="SampleAdvice"/>
<Route Url="/v1/dock-sheet" Method="POST" Call="ReceiveSheet"/>
<Route Url="/v1/dock-sheet/sample" Method="GET" Call="SampleSheet"/>
<Route Url="/v1/weather/refresh" Method="POST" Call="RefreshWeather"/>
<Route Url="/v1/day" Method="POST" Call="MoveDay"/>
<Route Url="/v1/reset" Method="POST" Call="Reset"/>
<Route Url="/v1/settings" Method="GET" Call="GetSettings"/>
<Route Url="/v1/settings/:name" Method="PUT" Call="PutSetting"/>
<Route Url="/v1/health" Method="GET" Call="Health"/>
</Routes>
}

/// A web page on another site can send simple form posts to this address without asking. Posts here
/// must be JSON, CSV or XML, which browsers only send across sites after a permission this API never gives.
ClassMethod OnPreDispatch(pUrl As %String, pMethod As %String, ByRef pContinue As %Boolean) As %Status
{
	set pContinue = 1
	if (pMethod '= "POST"), (pMethod '= "PUT") quit $$$OK
	set type = $zconvert($zstrip($piece(%request.ContentType, ";"), "<>W"), "L")
	if $listfind($listbuild("application/json", "text/csv", "application/xml", "text/xml"), type) quit $$$OK
	set pContinue = 0
	quit ..Fail(415, "Send this request with Content-Type: application/json")
}

ClassMethod NextLot() As %Status
{
	if ..Query("item") = "" quit ..Fail(400, "Which item? Add ?item=PART004 or ?item=Gingerbread Cookies (10 ct)")
	quit ..Answer(##class(SinceFriday.Lots).Next(..Query("item"), ..Query("asOf"), ..Query("minDays"), ..Query("boundary")))
}

ClassMethod GetHandover() As %Status
{
	quit ..Answer(##class(SinceFriday.Handover).Today())
}

ClassMethod PrintHandover() As %Status
{
	set status = ##class(SinceFriday.Sheet).Handover(..Query("paper", "a4"), .pdf)
	quit ..Paper(status, pdf, "handover-"_##class(SinceFriday.Clock).TodayText())
}

ClassMethod GetDashboards() As %Status
{
	quit ..Answer(##class(SinceFriday.Sheet).Dashboards())
}

ClassMethod PrintDashboards() As %Status
{
	set status = ##class(SinceFriday.Sheet).Print(..Query("name", "Since Friday/Warehouse"), ..Query("layout", "screen"), ..Query("sheets"), ..Query("paper", "a4"), ..Query("orientation", "landscape"), .pdf)
	quit ..Paper(status, pdf, "dashboard-"_##class(SinceFriday.Clock).TodayText())
}

ClassMethod Paper(status As %Status, pdf As %Stream.TmpBinary, name As %String) As %Status [ Private ]
{
	if $$$ISERR(status) quit ..Fail(400, $system.Status.GetErrorText(status))
	set %response.ContentType = "application/pdf", %response.CharSet = "", %response.NoCharSetConvert = 1
	do %response.SetHeader("Content-Disposition", "inline; filename="_name_".pdf")
	quit pdf.OutputToDevice()
}

ClassMethod GetSuppliers() As %Status
{
	quit ..Answer(##class(SinceFriday.Numbers).Suppliers())
}

ClassMethod GetOrders() As %Status
{
	quit ..Answer(##class(SinceFriday.Orders).List(..Query("state"), ..Query("due"), ..Query("limit")))
}

ClassMethod GetIssues() As %Status
{
	quit ..Answer(##class(SinceFriday.Issues).List($select(..Query("status") = "all": "all", 1: "open")))
}

ClassMethod CloseIssue(uid As %String) As %Status
{
	set status = ##class(SinceFriday.Issues).Close(uid, ..Body().note)
	quit ..Done(status, {"closed": (uid)})
}

ClassMethod ReceiveTruck(uid As %String) As %Status
{
	set body = ..Body()
	set status = ##class(SinceFriday.Dock).Receive(uid, body.arrived, body.lines)
	if $$$ISOK(status) set status = ##class(SinceFriday.Shift).Refresh()
	quit ..Done(status, {"received": (uid), "receipt": (##class(SinceFriday.Dock).Totals(uid))})
}

/// The receipt for the supplier, as a UBL 2.1 ReceiptAdvice.
ClassMethod GetReceipt(uid As %String) As %Status
{
	set status = ##class(SinceFriday.UBL.ReceiptAdvice).Write(uid, .document, .number)
	if $$$ISERR(status) quit ..Fail(404, $system.Status.GetErrorText(status))
	quit ..Document(document, number_".xml")
}

/// A supplier announces a truck with a UBL 2.1 DespatchAdvice.
ClassMethod AnnounceTruck() As %Status
{
	if '$isobject(%request.Content) || (%request.Content.Size = 0) quit ..Fail(400, "Send a UBL 2.1 DespatchAdvice as the body of the request")
	set status = ##class(SinceFriday.UBL.Service).Announce(%request.Content, .outcome)
	if $$$ISERR(status) quit ..Fail(502, $system.Status.GetErrorText(status))
	if outcome.code '= 200 quit ..Fail(outcome.code, outcome.message)
	if 'outcome.again set status = ##class(SinceFriday.Shift).Refresh()
	set warnings = []
	for i = 1:1:outcome.warnings.Count() { do warnings.%Push(outcome.warnings.GetAt(i)) }
	set answer = {"truck": (outcome.truckUid), "document": (outcome.documentId), "warnings": (warnings)}
	do answer.%Set("again", outcome.again, "boolean")
	quit ..Done(status, answer)
}

/// The sample in ubl/samples, to try it out and to copy.
ClassMethod SampleAdvice() As %Status
{
	set file = ##class(%Stream.FileBinary).%New()
	$$$QuitOnError(file.LinkToFile(##class(SinceFriday.Setup).Folder("ubl")_"samples/despatch-advice.xml"))
	quit ..Document(file, "despatch-advice.xml")
}

/// XML goes out byte by byte, as it was written and checked.
ClassMethod Document(xml As %Stream.Object, name As %String) As %Status [ Private ]
{
	set %response.ContentType = "application/xml", %response.CharSet = "", %response.NoCharSetConvert = 1
	do %response.SetHeader("Content-Disposition", "attachment; filename="_name)
	quit xml.OutputToDevice()
}

ClassMethod ReceiveSheet() As %Status
{
	set text = ..Text()
	if $isobject(%request.Content), '%request.Content.AtEnd quit ..Fail(400, "A dock sheet can have up to 1 MB")
	set result = ##class(SinceFriday.Dock).ReceiveSheet(text)
	set status = $$$OK
	if result.trucks > 0 set status = ##class(SinceFriday.Shift).Refresh()
	if $$$ISOK(status), result.trucks = 0, result.errors.%Size() quit ..Fail(400, result.errors.%Get(0))
	quit ..Done(status, result)
}

/// The dock sheet of our own data set, as the guard wrote it.
ClassMethod SampleSheet() As %Status
{
	set file = ##class(%Stream.FileCharacter).%New()
	$$$QuitOnError(file.LinkToFile(##class(SinceFriday.Setup).Folder("data")_"dock-sheet.csv"))
	set %response.ContentType = "text/csv"
	do %response.SetHeader("Content-Disposition", "attachment; filename=dock-sheet.csv")
	quit file.OutputToDevice()
}

ClassMethod RefreshWeather() As %Status
{
	set status = ##class(SinceFriday.Weather.Service).Now(.result)
	if $$$ISERR(status) quit ..Fail(502, $system.Status.GetErrorText(status))
	set status = ##class(SinceFriday.Shift).Refresh()
	quit ..Done(status, {"readings": (result.readings), "spellsAhead": (result.spellsAhead), "spellsNew": (result.spellsNew), "spellsWithdrawn": (result.spellsWithdrawn)})
}

ClassMethod MoveDay() As %Status
{
	set date = ..Body().date
	quit ..Done(##class(SinceFriday.Shift).MoveTo(date), {"day": (date)})
}

ClassMethod Reset() As %Status
{
	quit ..Done(##class(SinceFriday.Shift).Reset(), {"day": (##class(SinceFriday.Clock).TodayText())})
}

ClassMethod GetSettings() As %Status
{
	quit ..Answer(##class(SinceFriday.Config).List())
}

/// Changing a rule recalculates everything that depends on it.
ClassMethod PutSetting(name As %String) As %Status
{
	if name = "asOf" quit ..Fail(400, "Use POST /v1/day to move the business date")
	// Addresses this server calls are not for everybody who can open the page.
	if $listfind($listbuild("recordedUrl", "liveUrl", "location"), name) quit ..Fail(400, "Change "_name_" in IRIS: do ##class(SinceFriday.Config).Set(...)")
	set value = ..Body().value
	set status = ##class(SinceFriday.Config).Set(name, value)
	if $$$ISERR(status) quit ..Fail(400, $system.Status.GetErrorText(status))
	if $listfind($listbuild("dampLimit", "dampHours", "indoorTemperature", "weatherSource"), name) {
		set status = ##class(SinceFriday.Weather.Service).Now()
		if $$$ISERR(status) quit ..Fail(502, $system.Status.GetErrorText(status))
	}
	quit ..Done(##class(SinceFriday.Shift).Refresh(), {"name": (name), "value": (value)})
}

ClassMethod Health() As %Status
{
	set weather = ##class(SinceFriday.Weather.Status).Current()
	quit ..Answer({"status": ($select($get(^SinceFriday.Ready): "ok", 1: "starting")), "day": (##class(SinceFriday.Clock).TodayText()), "production": (##class(Ens.Director).IsProductionRunning()), "weather": ($select(weather.error = "": "ok", 1: weather.error))})
}

// ---------------------------------------------------------------- helpers

ClassMethod Query(name As %String, default As %String = "") As %String [ Private ]
{
	set value = $get(%request.Data(name, 1))
	quit $select(value = "": default, 1: value)
}

ClassMethod Text() As %String [ Private ]
{
	if '$isobject(%request.Content) quit ""
	quit $zconvert(%request.Content.Read(1000000), "I", "UTF8")
}

ClassMethod Body() As %DynamicObject [ Private ]
{
	try {
		set body = ##class(%DynamicAbstractObject).%FromJSON(..Text())
	} catch {
		set body = {}
	}
	if $isobject(body), body.%IsA("%DynamicObject") quit body
	quit {}
}

ClassMethod Done(status As %Status, body As %DynamicObject) As %Status [ Private ]
{
	if $$$ISERR(status) quit ..Fail(400, $system.Status.GetErrorText(status))
	quit ..Answer(body)
}

/// Answer with JSON. An object with "error" in it sets the HTTP status.
ClassMethod Answer(body As %DynamicAbstractObject) As %Status [ Private ]
{
	if body.%IsA("%DynamicObject"), body.%GetTypeOf("error") = "number" quit ..Fail(body.error, body.message)
	do body.%ToJSON()
	quit $$$OK
}

ClassMethod Fail(code As %Integer, message As %String) As %Status [ Private ]
{
	set %response.Status = code_" "_$case(code, 400: "Bad Request", 404: "Not Found", 409: "Conflict", 413: "Content Too Large", 415: "Unsupported Media Type", 502: "Bad Gateway", : "Error")
	set body = {"error": (code), "message": ($replace(message, "ERROR #5001: ", ""))}
	do body.%ToJSON()
	quit $$$OK
}

}
