/// Store orders: late or not on the business date, and whether they can be packed from the shelf.
Class SinceFriday.Cube.Orders Extends %DeepSee.CubeDefinition [ DependsOn = (SC.Data.SalesOrder, SinceFriday.Rules, SinceFriday.OrderPlan) ]
{

XData Cube [ XMLNamespace = "http://www.intersystems.com/deepsee" ]
{
<cube name="SinceFridayOrders" displayName="Since Friday: store orders" sourceClass="SC.Data.SalesOrder" countMeasureName="%COUNT" defaultListing="Orders">
  <measure name="orderValue" displayName="Order value (USD)" aggregate="SUM" type="number" sourceProperty="orderValue" formatString="#,##0.00;"/>
  <dimension name="state" displayName="State" hasAll="false">
    <hierarchy name="H1"><level name="name" displayName="State" sourceExpression="##class(SinceFriday.Rules).OrderState(%source.orderStatus,%source.committedShipDate)"/></hierarchy>
  </dimension>
  <dimension name="readiness" displayName="Can be packed" hasAll="false">
    <hierarchy name="H1"><level name="answer" displayName="Can be packed" sourceExpression="##class(SinceFriday.Rules).OrderReadiness(%source.uid)"/></hierarchy>
  </dimension>
  <dimension name="waitsFor" displayName="Waits for" hasAll="false">
    <hierarchy name="H1"><level name="part" displayName="Waits for" sourceExpression="##class(SinceFriday.Rules).OrderWaitsFor(%source.uid)"/></hierarchy>
  </dimension>
  <dimension name="store" displayName="Store" hasAll="false">
    <hierarchy name="H1"><level name="name" displayName="Store" sourceExpression="##class(SinceFriday.Rules).CustomerName(%source.customerId)" nullReplacement="Unknown"/></hierarchy>
  </dimension>
  <dimension name="shipBy" displayName="Committed ship date" type="time" hasAll="false" sourceProperty="committedShipDate">
    <hierarchy name="H1">
      <level name="week" displayName="Week" timeFunction="WeekYear"/>
      <level name="day" displayName="Day" timeFunction="DayMonthYear"/>
    </hierarchy>
  </dimension>
  <listing name="Orders" fieldList="uid,customerId,orderStatus,requestedShipDate,committedShipDate,orderValue"/>
</cube>
}

}
