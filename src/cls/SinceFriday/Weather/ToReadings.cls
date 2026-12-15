/// Data transformation: the weather service's lists become one reading per hour, with the humidity
/// that the same air has inside the warehouse.
Class SinceFriday.Weather.ToReadings Extends Ens.DataTransformDTL [ DependsOn = (SinceFriday.Weather.Forecast, SinceFriday.Weather.Readings, SinceFriday.Weather.Air) ]
{

Parameter IGNOREMISSINGSOURCE = 1;

Parameter REPORTERRORS = 1;

XData DTL [ XMLNamespace = "http://www.intersystems.com/dtl" ]
{
<transform sourceClass='SinceFriday.Weather.Forecast' targetClass='SinceFriday.Weather.Readings' create='new' language='objectscript' >
<assign value='source.source' property='target.source' action='set' />
<assign value='source.issued' property='target.issued' action='set' />
<assign value='source.siteLocationId' property='target.siteLocationId' action='set' />
<assign value='##class(SinceFriday.Config).Get("indoorTemperature")' property='indoor' action='set' />
<foreach property='source.times()' key='k' >
<assign value='$translate(source.times.GetAt(k),"T"," ")_":00"' property='target.hours.(k).readingTime' action='set' />
<assign value='source.temperature.GetAt(k)' property='target.hours.(k).outdoorTemperature' action='set' />
<assign value='source.humidity.GetAt(k)' property='target.hours.(k).outdoorHumidity' action='set' />
<assign value='source.dewPoint.GetAt(k)' property='target.hours.(k).dewPoint' action='set' />
<assign value='##class(SinceFriday.Weather.Air).IndoorHumidity(source.dewPoint.GetAt(k),indoor)' property='target.hours.(k).indoorHumidity' action='set' />
</foreach>
</transform>
}

}
