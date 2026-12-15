/// Damp-air calculations in Embedded Python, see src/python/sincefriday_damp.py.
Class SinceFriday.Weather.Air [ Abstract, Final ]
{

/// Relative humidity (%) of outdoor air after it reaches the indoor temperature.
ClassMethod IndoorHumidity(dewPoint As %Numeric, indoorTemperature As %Numeric) As %Numeric [ Language = python ]
{
    from sincefriday_damp import indoor_humidity

    return round(indoor_humidity(float(dewPoint), float(indoorTemperature)), 1)
}

/// Damp spells in a list of hours. Takes and returns JSON text.
ClassMethod Spells(hours As %String, limit As %Numeric, minHours As %Integer) As %String [ Language = python ]
{
    import json
    from sincefriday_damp import damp_spells

    rows = json.loads(hours)
    return json.dumps(damp_spells([r[0] for r in rows], [r[1] for r in rows], float(limit), int(minHours)))
}

}
