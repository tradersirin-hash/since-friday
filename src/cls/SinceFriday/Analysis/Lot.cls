/// Analysis of an issue from SinceFridayLotCrossing: can orders still use the lot, or what else can it do?
Class SinceFriday.Analysis.Lot Extends Ens.BusinessProcessBPL [ ClassType = persistent, DependsOn = (SinceFriday.Analysis.Context, SinceFriday.Facts), ProcedureBlock ]
{

XData BPL [ XMLNamespace = "http://www.intersystems.com/bpl" ]
{
<process language='objectscript' request='SC.Core.BP.Message.IssueAnalysisRequest' response='Ens.Response' height='2000' width='2000' contextsuperclass='SinceFriday.Analysis.Context' >
<sequence xend='200' yend='900' >
<code name='Open the issue and look up the lot' xpos='200' ypos='250' ><![CDATA[ do context.Load(request) ]]></code>
<code name='Cause and impact' xpos='200' ypos='350' >
<![CDATA[
	set facts = context.Facts(), minimum = ##class(SinceFriday.Config).Get("minDays")
	set need = $select(##class(SinceFriday.Config).Get("boundary") = "ship": minimum_" days or more", 1: "more than "_minimum_" days")
	set cause = "The lot expires on "_facts.expiresName_", "_##class(SinceFriday.Facts).Plural(facts.daysLeft, "day")_" from today. Stores need "_need_"."
	if facts.situation = "too late" { set impact = ##class(SinceFriday.Facts).Count(facts.quantity)_" x "_facts.name_" ("_context.Money(facts.value)_") can no longer go into baskets." }
	else { set impact = ##class(SinceFriday.Facts).Count(facts.quantity)_" x "_facts.name_" ("_context.Money(facts.value)_") can ship today and not on the next working day. "_##class(SinceFriday.Facts).Plural(facts.orders, "ready order")_" need "_##class(SinceFriday.Facts).Count(facts.unitsForOrders)_" of them." }
	do context.Explain(cause, impact)
]]></code>
<switch name='Can it still go out?' xpos='200' ypos='450' xend='200' yend='750' >
<case name='Orders can use it' condition='context.situation="orders can use it"' >
<code name='Pack those orders today' xpos='335' ypos='600' >
<![CDATA[
	set facts = context.Facts()
	do context.Option("Pack and ship "_##class(SinceFriday.Facts).Plural(facts.orders, "order")_" today", "They need "_##class(SinceFriday.Facts).Count(facts.unitsForOrders)_" units from bin "_facts.bin_" and are worth "_context.Money(facts.orderValue)_". After today they need a fresh lot.", 1, 0, 4)
	if facts.unitsForOrders < facts.quantity do context.Option("Offer the rest to a store today", ##class(SinceFriday.Facts).Count(facts.quantity - facts.unitsForOrders)_" units are left over. A store that takes them today gets "_##class(SinceFriday.Facts).Plural(facts.daysLeft, "day")_" of shelf life.", 0, 0, 4)
]]></code>
</case>
<case name='No order needs it' condition='context.situation="no order needs it"' >
<code name='Offer it to a store today' xpos='605' ypos='600' >
<![CDATA[
	set facts = context.Facts()
	do context.Option("Offer it to a store today", "No open order takes this lot. A store that takes it today still gets "_##class(SinceFriday.Facts).Plural(facts.daysLeft, "day")_" of shelf life.", 1, 0, 4)
]]></code>
</case>
<default name='Too late' >
<code name='Take it off the pick list' xpos='875' ypos='600' >
<![CDATA[
	set facts = context.Facts()
	do context.Option("Move it out of the pick area", "Bin "_facts.bin_". It is good to eat until "_facts.expiresName_": staff shop, food bank or a sale nearby.", 1, 0, 2)
]]></code>
</default>
</switch>
<code name='Save' xpos='200' ypos='800' ><![CDATA[
	do context.Option("Leave it", "It stays on the shelf and expires on "_context.Facts().expiresName_".", 0, context.Facts().value, 0)
	do context.Finish()
]]></code>
</sequence>
</process>
}

}
