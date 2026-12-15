/// Analysis of an issue from SinceFridayDampSpell: which lots lie in the damp air and what to do before it comes.
Class SinceFriday.Analysis.Damp Extends Ens.BusinessProcessBPL [ ClassType = persistent, DependsOn = (SinceFriday.Analysis.Context, SinceFriday.Facts), ProcedureBlock ]
{

XData BPL [ XMLNamespace = "http://www.intersystems.com/bpl" ]
{
<process language='objectscript' request='SC.Core.BP.Message.IssueAnalysisRequest' response='Ens.Response' height='2000' width='2000' contextsuperclass='SinceFriday.Analysis.Context' >
<sequence xend='200' yend='900' >
<code name='Open the issue and look up the damp spell' xpos='200' ypos='250' ><![CDATA[ do context.Load(request) ]]></code>
<code name='Cause and impact' xpos='200' ypos='350' >
<![CDATA[
	set facts = context.Facts()
	set cause = "Mild, wet air from "_facts.startName_" to "_facts.endName_" ("_##class(SinceFriday.Facts).Plural(facts.hours, "hour")_"). At the temperature near the dock doors it reaches "_facts.peak_"% humidity."
	set impact = ##class(SinceFriday.Facts).Plural(facts.lotCount, "lot")_" ("_##class(SinceFriday.Facts).Count(facts.units)_" units, "_context.Money(facts.value)_") lie where the outside air reaches them and tolerate less than that."
	do context.Explain(cause, impact)
]]></code>
<if name='Is anything in the way?' condition='context.Facts().lotCount>0' xpos='200' ypos='450' xend='200' yend='750' >
<true>
<code name='Move the lots' xpos='335' ypos='600' >
<![CDATA[
	set facts = context.Facts(), first = facts.lots.%Get(0)
	set when = $select(facts.situation = "now": "now", 1: "before "_facts.startName)
	do context.Option("Move "_##class(SinceFriday.Facts).Plural(facts.lotCount, "lot")_" "_when, "From the dock floor and aisle A to aisle B, C or the dry room. Start with "_first.name_" in "_first.bin_": "_$zconvert($extract(first.effect), "L")_$extract(first.effect, 2, *)_".", 1, 0, facts.lotCount * 0.25)
	do context.Option("Keep the dock doors shut", "Unload one truck at a time from "_facts.startName_" to "_facts.endName_". Slower, and the stock stays where it is.", 0, 0, facts.hours)
]]></code>
</true>
<false>
<code name='Nothing to move' xpos='65' ypos='600' >
<![CDATA[
	do context.Option("Keep the dock doors shut", "No lot that can still ship lies in the damp air. Keep it that way: put new pallets straight into aisle B or C.", 1, 0, 0)
]]></code>
</false>
</if>
<code name='Save' xpos='200' ypos='800' ><![CDATA[
	do context.Option("Do nothing", "The stock in the way takes the damp.", 0, context.Facts().value, 0)
	do context.Finish()
]]></code>
</sequence>
</process>
}

}
