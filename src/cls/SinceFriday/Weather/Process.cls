/// Business process: translate the forecast, keep the readings, find the damp spells.
/// SCO's Business KPI SinceFridayDampSpell turns a new spell into an issue.
Class SinceFriday.Weather.Process Extends Ens.BusinessProcessBPL [ ClassType = persistent, DependsOn = (SinceFriday.Weather.ToReadings, SinceFriday.Weather.Store), ProcedureBlock ]
{

XData BPL [ XMLNamespace = "http://www.intersystems.com/bpl" ]
{
<process language='objectscript' request='SinceFriday.Weather.Forecast' response='SinceFriday.Weather.Result' height='2000' width='2000' >
<context>
<property name='readings' type='SinceFriday.Weather.Readings' instantiate='0' />
</context>
<sequence xend='200' yend='550' >
<transform name='What it means inside' class='SinceFriday.Weather.ToReadings' source='request' target='context.readings' xpos='200' ypos='250' />
<assign name='Keep the readings' property='response.readings' value='##class(SinceFriday.Weather.Store).SaveReadings(context.readings)' action='set' xpos='200' ypos='350' />
<code name='Find the damp spells' xpos='200' ypos='450' >
<![CDATA[
	do ##class(SinceFriday.Weather.Store).SaveSpells(context.readings, .ahead, .new, .withdrawn)
	set response.spellsAhead = ahead, response.spellsNew = new, response.spellsWithdrawn = withdrawn
]]></code>
</sequence>
</process>
}

}
