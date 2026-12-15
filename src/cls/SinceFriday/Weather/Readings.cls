/// A forecast translated to what it means inside the warehouse.
Class SinceFriday.Weather.Readings Extends Ens.Request
{

Property source As %String(MAXLEN = 200);

Property issued As %Date;

Property siteLocationId As %String(MAXLEN = 128);

Property hours As list Of SinceFriday.Weather.Reading;

}
