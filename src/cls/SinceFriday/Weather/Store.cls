/// Writes readings and damp spells to SCO's data model.
Class SinceFriday.Weather.Store [ Abstract, Final ]
{

/// One record per hour; a newer forecast replaces the values of the same hour.
ClassMethod SaveReadings(readings As SinceFriday.Weather.Readings) As %Integer
{
	for i = 1:1:readings.hours.Count() {
		set hour = readings.hours.GetAt(i)
		set uid = readings.siteLocationId_"|"_$translate($extract(hour.readingTime, 1, 13), " ", "T")
		set row = ##class(SC.Core.Util.ScObjectUtil).getObjectByUid("HumidityReading", uid)
		if '$isobject(row) set row = ##class(SC.Data.HumidityReading).%New(), row.uid = uid
		set row.siteLocationId = readings.siteLocationId, row.readingTime = hour.readingTime
		set row.outdoorTemperature = hour.outdoorTemperature, row.outdoorHumidity = hour.outdoorHumidity
		set row.dewPoint = hour.dewPoint, row.indoorHumidity = hour.indoorHumidity
		set row.forecastIssued = $zdate(readings.issued, 3)_" 00:00:00", row.source = readings.source
		$$$ThrowOnError(row.%Save())
	}
	quit readings.hours.Count()
}

/// Find the spells in the readings and match them with the spells SCO already knows. Two spells that
/// overlap are the same one: a forecast may move its start by a few hours, and that must not raise a
/// second issue. A spell that no longer shows up in the forecast is withdrawn, which closes its issue.
ClassMethod SaveSpells(readings As SinceFriday.Weather.Readings, Output ahead As %Integer, Output new As %Integer, Output withdrawn As %Integer)
{
	set (ahead, new, withdrawn) = 0
	set count = readings.hours.Count() quit:count=0
	set hours = []
	for i = 1:1:count {
		set hour = readings.hours.GetAt(i)
		do hours.%Push([(hour.readingTime), (+hour.indoorHumidity)])
	}
	set first = readings.hours.GetAt(1).readingTime, site = readings.siteLocationId
	set spells = ##class(SinceFriday.Weather.Air).Spells(hours.%ToJSON(), ##class(SinceFriday.Config).Get("dampLimit"), ##class(SinceFriday.Config).Get("dampHours"))
	set spells = ##class(%DynamicAbstractObject).%FromJSON(spells)

	set iterator = spells.%GetIterator()
	while iterator.%GetNext(.index, .spell) {
		set start = spell.start, end = spell.end, id = ""
		&sql(SELECT TOP 1 %ID INTO :id FROM SC_Data.DampSpell WHERE siteLocationId = :site AND startTime <= :end AND endTime >= :start ORDER BY startTime)
		if SQLCODE = 0 {
			set row = ##class(SC.Data.DampSpell).%OpenId(id)
		} else {
			set row = ##class(SC.Data.DampSpell).%New(), row.siteLocationId = site
			set row.uid = "DAMP-"_$translate($extract(start, 1, 13), " ", "-")
			if ##class(SinceFriday.Rules).SpellState(start, end) '= "Past" set new = new + 1
		}
		set row.startTime = start, row.endTime = end, row.hours = spell.hours, row.withdrawn = 0
		set row.peakHumidity = spell.peak, row.peakTime = spell."peak_at"
		set row.forecastIssued = $zdate(readings.issued, 3)_" 00:00:00", row.source = readings.source
		$$$ThrowOnError(row.%Save())
		set seen(row.%Id()) = ""
		if ##class(SinceFriday.Rules).SpellState(start, end) '= "Past" set ahead = ahead + 1
	}

	&sql(DECLARE known CURSOR FOR SELECT %ID INTO :id FROM SC_Data.DampSpell WHERE siteLocationId = :site AND startTime >= :first AND withdrawn = 0)
	&sql(OPEN known)
	for {
		&sql(FETCH known)
		quit:SQLCODE
		if '$data(seen(id)) set gone(id) = ""
	}
	&sql(CLOSE known)
	set id = ""
	for {
		set id = $order(gone(id)) quit:id=""
		set row = ##class(SC.Data.DampSpell).%OpenId(id), row.withdrawn = 1
		$$$ThrowOnError(row.%Save())
		set withdrawn = withdrawn + 1
	}
}

}
