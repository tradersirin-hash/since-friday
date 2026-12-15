/// Analysis of an issue from SinceFridayTruckMissing: where is the truck, who waits for it, who to ask first.
Class SinceFriday.Analysis.Truck Extends Ens.BusinessProcessBPL [ ClassType = persistent, DependsOn = (SinceFriday.Analysis.Context, SinceFriday.Facts), ProcedureBlock ]
{

XData BPL [ XMLNamespace = "http://www.intersystems.com/bpl" ]
{
<process language='objectscript' request='SC.Core.BP.Message.IssueAnalysisRequest' response='Ens.Response' height='2000' width='2000' contextsuperclass='SinceFriday.Analysis.Context' >
<sequence xend='200' yend='900' >
<code name='Open the issue and look up the truck' xpos='200' ypos='250' ><![CDATA[ do context.Load(request) ]]></code>
<code name='Cause and impact' xpos='200' ypos='350' >
<![CDATA[
	set facts = context.Facts(), first = facts.load.%Get(0)
	set cause = "Due "_facts.dueName_" from "_facts.supplier_" with "_facts.carrier_", no receipt in SCO."
	if facts.%IsDefined("kmLeft") set cause = cause_" Last seen about "_##class(SinceFriday.Facts).Count(facts.kmLeft)_" km from the warehouse"_$select(facts.%IsDefined("kmTotal"): ", on a way of "_##class(SinceFriday.Facts).Count(facts.kmTotal)_" km.", 1: ".")
	set impact = "It carries "_##class(SinceFriday.Facts).Count(first.quantity)_" x "_first.name_". Alone it would release "_##class(SinceFriday.Facts).Plural(facts.ordersReleased, "waiting store order")_" worth "_context.Money(facts.valueReleased)_", "_facts.releasedDueSoon_" of them due within a week."
	do context.Explain(cause, impact)
]]></code>
<switch name='Where is it?' xpos='200' ypos='450' xend='200' yend='750' >
<case name='Near the warehouse' condition='context.situation="near"' >
<code name='Look at the dock, then call the carrier' xpos='335' ypos='600' >
<![CDATA[
	set facts = context.Facts()
	do context.Option("Look at the dock first", "It was last seen "_facts.kmLeft_" km away and is "_##class(SinceFriday.Facts).Plural(facts.daysOverdue, "day")_" overdue. It may be standing here without a receipt. Found it: book it in.", 1, 0, 0.5)
	do context.Option("Call "_facts.carrier, "Ask for today's position and an hour of arrival.", 0, 0, 1)
]]></code>
</case>
<case name='Barely left' condition='context.situation="barely left"' >
<code name='Ask the supplier for another truck' xpos='605' ypos='600' >
<![CDATA[
	set facts = context.Facts()
	do context.Option("Call "_facts.supplier, "The load has covered "_facts.travelled_"% of the way. Ask for a part shipment from another depot, do not wait for this one.", 1, 0, 72)
	do context.Option("Call "_facts.carrier, "Ask why it stands still and when it will move.", 0, 0, 24)
]]></code>
</case>
<default name='Under way or unknown' >
<code name='Ask the carrier for a new date' xpos='875' ypos='600' >
<![CDATA[
	set facts = context.Facts()
	do context.Option("Call "_facts.carrier, "Ask for today's position and a new date."_$select(facts.%IsDefined("kmLeft"): " "_##class(SinceFriday.Facts).Count(facts.kmLeft)_" km were left.", 1: ""), 1, 0, 24)
	do context.Option("Call "_facts.supplier, "Ask whether the load left complete.", 0, 0, 24)
]]></code>
</default>
</switch>
<code name='Save' xpos='200' ypos='800' ><![CDATA[
	do context.Option("Pack other orders first", "Leave the waiting orders for tomorrow and pack the ones that are ready.", 0, 0, 24)
	do context.Finish()
]]></code>
</sequence>
</process>
}

}
