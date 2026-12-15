/// One hour of weather at the warehouse and what it means indoors.
Class SC.Data.HumidityReading Extends SC.Core.Data.CustomObjectBase [ Not ProcedureBlock ]
{

/// Warehouse the reading is for.
Property siteLocationId As %String(MAXLEN = "");

/// Hour, local time at the warehouse.
Property readingTime As %DateTime;

/// Outdoor temperature (°C).
Property outdoorTemperature As %Numeric(SCALE = 1);

/// Outdoor relative humidity (%).
Property outdoorHumidity As %Numeric(SCALE = 1);

/// Outdoor dew point (°C).
Property dewPoint As %Numeric(SCALE = 1);

/// Relative humidity of that air once it has the indoor temperature (%).
Property indoorHumidity As %Numeric(SCALE = 1);

/// Day the forecast was issued.
Property forecastIssued As %DateTime;

/// Where the weather came from.
Property source As %String(MAXLEN = 200);

Index timeIndex On readingTime;

}
