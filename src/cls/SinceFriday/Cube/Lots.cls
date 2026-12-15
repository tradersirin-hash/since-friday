/// Lots on the shelf, by what can still be done with them on the business date.
Class SinceFriday.Cube.Lots Extends %DeepSee.CubeDefinition [ DependsOn = (SC.Data.ProductInventory, SinceFriday.Rules) ]
{

XData Cube [ XMLNamespace = "http://www.intersystems.com/deepsee" ]
{
<cube name="SinceFridayLots" displayName="Since Friday: lots on the shelf" sourceClass="SC.Data.ProductInventory" countMeasureName="%COUNT" defaultListing="Lots">
  <measure name="quantity" displayName="Units" aggregate="SUM" type="number" formatString="#,##0" sourceProperty="quantity"/>
  <measure name="value" displayName="Value at purchase cost (USD)" aggregate="SUM" type="number" sourceExpression="%source.quantity*##class(SinceFriday.Rules).UnitCost(%source.productId)" formatString="#,##0.00;"/>
  <measure name="stuck" displayName="Units that cannot ship" aggregate="SUM" type="number" formatString="#,##0" sourceExpression="$select(##class(SinceFriday.Rules).CanShip(%source.expirationDate,##class(SinceFriday.Clock).Today()):0,1:%source.quantity)"/>
  <dimension name="product" displayName="Item" hasAll="false">
    <hierarchy name="H1"><level name="name" displayName="Item" sourceExpression="##class(SinceFriday.Rules).ProductName(%source.productId)" nullReplacement="Unknown"/></hierarchy>
  </dimension>
  <dimension name="state" displayName="State" hasAll="false">
    <hierarchy name="H1"><level name="name" displayName="State" sourceExpression="##class(SinceFriday.Rules).LotState(%source.expirationDate)"/></hierarchy>
  </dimension>
  <dimension name="canShip" displayName="Can still ship" hasAll="false">
    <hierarchy name="H1"><level name="answer" displayName="Can still ship" sourceExpression="$select(##class(SinceFriday.Rules).CanShip(%source.expirationDate,##class(SinceFriday.Clock).Today()):&quot;Yes&quot;,1:&quot;No&quot;)"/></hierarchy>
  </dimension>
  <dimension name="crossing" displayName="Crosses the shipping line" hasAll="false">
    <hierarchy name="H1"><level name="answer" displayName="Crosses the shipping line" sourceExpression="$select(##class(SinceFriday.Rules).LotCrossing(%source.expirationDate)=&quot;No&quot;:&quot;No&quot;,1:&quot;Yes&quot;)"/></hierarchy>
  </dimension>
  <dimension name="expiry" displayName="Expires" type="time" hasAll="false" sourceProperty="expirationDate">
    <hierarchy name="H1">
      <level name="month" displayName="Month" timeFunction="MonthYear"/>
      <level name="day" displayName="Day" timeFunction="DayMonthYear"/>
    </hierarchy>
  </dimension>
  <calculatedMember name="stuckShare" displayName="Cannot ship (%)" dimension="MEASURES" valueExpression="100*[MEASURES].[stuck]/[MEASURES].[quantity]" formatString="#.0"/>
  <listing name="Lots" fieldList="uid,productId,quantity,expirationDate,siteLocationId"/>
</cube>
}

}
