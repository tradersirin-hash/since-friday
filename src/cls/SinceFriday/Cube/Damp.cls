/// Damp spells: periods in which the air inside the warehouse is too humid for the stock.
Class SinceFriday.Cube.Damp Extends %DeepSee.CubeDefinition [ DependsOn = (SC.Data.DampSpell, SinceFriday.Rules) ]
{

XData Cube [ XMLNamespace = "http://www.intersystems.com/deepsee" ]
{
<cube name="SinceFridayDamp" displayName="Since Friday: damp spells" sourceClass="SC.Data.DampSpell" countMeasureName="%COUNT" defaultListing="Spells">
  <measure name="hours" displayName="Damp hours" aggregate="SUM" type="integer" sourceProperty="hours"/>
  <measure name="peak" displayName="Highest humidity inside (%)" aggregate="MAX" type="number" sourceProperty="peakHumidity"/>
  <dimension name="state" displayName="State" hasAll="false">
    <hierarchy name="H1"><level name="name" displayName="State" sourceExpression="##class(SinceFriday.Rules).SpellState(%source.startTime,%source.endTime,%source.withdrawn)"/></hierarchy>
  </dimension>
  <dimension name="start" displayName="Starts" type="time" hasAll="false" sourceProperty="startTime">
    <hierarchy name="H1"><level name="day" displayName="Day" timeFunction="DayMonthYear"/></hierarchy>
  </dimension>
  <listing name="Spells" fieldList="uid,siteLocationId,startTime,endTime,hours,peakHumidity,peakTime,source"/>
</cube>
}

}
