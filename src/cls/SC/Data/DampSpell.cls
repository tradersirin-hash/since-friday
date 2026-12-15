/// A period in which the air inside the warehouse is humid enough to harm the stock.
/// One record per spell: SCO never raises a second issue for a record whose issue was closed,
/// so each new spell has to be a new record to raise a new issue.
Class SC.Data.DampSpell Extends SC.Core.Data.CustomObjectBase [ Not ProcedureBlock ]
{

/// Lets the analytics cube pick up new and changed spells by itself.
Parameter DSTIME = "AUTO";

/// Warehouse the spell is about.
Property siteLocationId As %String(MAXLEN = "");

/// First damp hour, local time at the warehouse.
Property startTime As %DateTime;

/// Last damp hour, local time at the warehouse.
Property endTime As %DateTime;

/// Length in hours.
Property hours As %Integer;

/// Highest humidity inside (%).
Property peakHumidity As %Numeric(SCALE = 1);

/// Hour of the peak.
Property peakTime As %DateTime;

/// A later forecast no longer shows this spell.
Property withdrawn As %Boolean [ InitialExpression = 0 ];

/// Day the forecast was issued.
Property forecastIssued As %DateTime;

/// Where the weather came from.
Property source As %String(MAXLEN = 200);

}
