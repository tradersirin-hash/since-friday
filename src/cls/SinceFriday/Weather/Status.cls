/// When the last forecast came in and what went wrong since. One row.
Class SinceFriday.Weather.Status Extends %Persistent [ Final ]
{

Property key As %String [ InitialExpression = "weather", Required ];

Property source As %String(MAXLEN = 200);

Property issued As %Date;

/// UTC
Property receivedAt As %TimeStamp;

/// Empty when the last attempt worked.
Property error As %String(MAXLEN = 1000);

Index keyIndex On key [ IdKey, Unique ];

ClassMethod Current() As SinceFriday.Weather.Status
{
	set row = ..%OpenId("weather")
	quit $select($isobject(row): row, 1: ..%New())
}

ClassMethod Received(forecast As SinceFriday.Weather.Forecast)
{
	set row = ..Current()
	set row.source = forecast.source, row.issued = forecast.issued
	set row.receivedAt = $zdatetime($ztimestamp, 3), row.error = ""
	$$$ThrowOnError(row.%Save())
}

ClassMethod Failed(message As %String)
{
	set row = ..Current(), row.error = $extract(message, 1, 1000)
	$$$ThrowOnError(row.%Save())
}

}
