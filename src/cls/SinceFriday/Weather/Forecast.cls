/// A weather forecast as the weather service sent it: one value per hour in each list.
Class SinceFriday.Weather.Forecast Extends Ens.Request
{

Property source As %String(MAXLEN = 200);

/// Day the forecast was made.
Property issued As %Date;

/// SCO location the forecast is for.
Property siteLocationId As %String(MAXLEN = 128);

/// Hours in warehouse time, such as 2026-12-14T02:00.
Property times As list Of %String;

/// °C
Property temperature As list Of %Numeric;

/// Outdoor relative humidity, %
Property humidity As list Of %Numeric;

/// °C
Property dewPoint As list Of %Numeric;

}
