/// One hour in warehouse terms.
Class SinceFriday.Weather.Reading Extends (%SerialObject, %XML.Adaptor)
{

Property readingTime As %TimeStamp;

Property outdoorTemperature As %Numeric;

Property outdoorHumidity As %Numeric;

Property dewPoint As %Numeric;

/// Humidity of that air at the temperature of the warehouse, %
Property indoorHumidity As %Numeric;

}
