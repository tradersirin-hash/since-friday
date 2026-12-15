/// Business service: asks the weather service for a forecast once an hour and passes it on.
/// Call Now() to ask at once and wait for the result.
Class SinceFriday.Weather.Service Extends Ens.BusinessService
{

Parameter ADAPTER = "Ens.InboundAdapter";

Property Adapter As Ens.InboundAdapter;

/// Business process that receives the forecast.
Property TargetConfigName As %String(MAXLEN = 128) [ InitialExpression = "Since Friday Weather Process" ];

/// Seconds to wait for the weather service.
Property Timeout As %Integer [ InitialExpression = 15 ];

Parameter SETTINGS = "TargetConfigName:Basic:selector?context={Ens.ContextSearch/ProductionItems?targets=1&productionName=@productionId},Timeout:Basic";

Method OnProcessInput(pInput As %RegisteredObject, Output pOutput As %RegisteredObject) As %Status
{
	set status = ..Fetch(.forecast)
	if $$$ISERR(status) {
		// The last forecast stays in place; the page says how old it is.
		do ##class(SinceFriday.Weather.Status).Failed($system.Status.GetErrorText(status))
		quit status
	}
	set status = ..SendRequestSync(..TargetConfigName, forecast, .pOutput, 60, "Forecast issued "_$zdate(forecast.issued, 3))
	if $$$ISOK(status) do ##class(SinceFriday.Weather.Status).Received(forecast)
	quit status
}

/// Ask the weather service and turn its JSON into a Forecast message.
Method Fetch(Output forecast As SinceFriday.Weather.Forecast) As %Status
{
	set status = $$$OK
	try {
		set location = ##class(SC.Core.Util.ScObjectUtil).getObjectByUid("Location", ##class(SinceFriday.Config).Get("location"))
		if '$isobject(location) $$$ThrowStatus($$$ERROR($$$GeneralError, "The warehouse is not in SCO's location table"))
		set live = (##class(SinceFriday.Config).Get("weatherSource") = "live")
		set url = ##class(SinceFriday.Config).Get($select(live: "liveUrl", 1: "recordedUrl"))
		do ##class(%Net.URLParser).Decompose(url, .part)

		set request = ##class(%Net.HttpRequest).%New()
		set request.Server = part("host"), request.Timeout = ..Timeout, request.OpenTimeout = ..Timeout
		if $get(part("port")) '= "" set request.Port = part("port")
		if part("scheme") = "https" set request.Https = 1, request.SSLConfiguration = "SinceFriday"
		do request.SetParam("latitude", $zstrip($piece(location.coordinates, ",", 1), "<>W"))
		do request.SetParam("longitude", $zstrip($piece(location.coordinates, ",", 2), "<>W"))
		do request.SetParam("hourly", "temperature_2m,relative_humidity_2m,dew_point_2m")
		do request.SetParam("timezone", "America/New_York")
		if live {
			do request.SetParam("past_days", "2"), request.SetParam("forecast_days", "5")
		} else {
			do request.SetParam("issued", ##class(SinceFriday.Clock).TodayText())
		}
		$$$ThrowOnError(request.Get(part("path")))
		set response = request.HttpResponse
		if response.StatusCode '= 200 {
			$$$ThrowStatus($$$ERROR($$$GeneralError, "The weather service answered "_response.StatusCode_" "_response.ReasonPhrase))
		}
		set body = ##class(%DynamicAbstractObject).%FromJSON(response.Data)

		set forecast = ##class(SinceFriday.Weather.Forecast).%New()
		set forecast.source = $select(live: "Open-Meteo, live", 1: "Open-Meteo, recorded")
		// The stand-in says of which day its recording is; the real service answers with the forecast of now.
		set forecast.issued = $select(body.issued = "": +$horolog, 1: $zdateh(body.issued, 3))
		set forecast.siteLocationId = location.uid
		set hourly = body.hourly, iterator = hourly.time.%GetIterator()
		while iterator.%GetNext(.index, .time) {
			// The service leaves hours open that it does not know yet.
			if hourly."dew_point_2m".%GetTypeOf(index) '= "number" continue
			do forecast.times.Insert(time)
			do forecast.temperature.Insert(hourly."temperature_2m".%Get(index))
			do forecast.humidity.Insert(hourly."relative_humidity_2m".%Get(index))
			do forecast.dewPoint.Insert(hourly."dew_point_2m".%Get(index))
		}
		if 'forecast.times.Count() $$$ThrowStatus($$$ERROR($$$GeneralError, "The forecast is empty"))
	} catch error {
		set status = error.AsStatus()
	}
	quit status
}

/// Fetch a forecast now and wait until it is processed.
ClassMethod Now(Output result As SinceFriday.Weather.Result) As %Status
{
	set status = ##class(Ens.Director).CreateBusinessService("Since Friday Weather", .service)
	if $$$ISERR(status) quit status
	quit service.ProcessInput(##class(Ens.StringContainer).%New("now"), .result)
}

}
