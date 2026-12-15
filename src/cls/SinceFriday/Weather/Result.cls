/// What the weather process did with a forecast.
Class SinceFriday.Weather.Result Extends Ens.Response
{

Property readings As %Integer;

/// Damp spells that are going on or still to come.
Property spellsAhead As %Integer;

/// Spells SCO did not know yet.
Property spellsNew As %Integer;

/// Spells an earlier forecast announced and this one does not.
Property spellsWithdrawn As %Integer;

}
