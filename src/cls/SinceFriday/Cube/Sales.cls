/// Sales order lines, for revenue by basket.
Class SinceFriday.Cube.Sales Extends %DeepSee.CubeDefinition [ DependsOn = (SC.Data.SalesOrderLine, SinceFriday.Rules) ]
{

XData Cube [ XMLNamespace = "http://www.intersystems.com/deepsee" ]
{
<cube name="SinceFridaySales" displayName="Since Friday: sales order lines" sourceClass="SC.Data.SalesOrderLine" countMeasureName="%COUNT" defaultListing="Lines">
  <measure name="revenue" displayName="Revenue (USD)" aggregate="SUM" type="number" sourceProperty="value" formatString="#,##0"/>
  <measure name="quantity" displayName="Baskets" aggregate="SUM" type="number" sourceProperty="quantity" formatString="#,##0"/>
  <dimension name="product" displayName="Basket" hasAll="false">
    <hierarchy name="H1"><level name="name" displayName="Basket" sourceExpression="##class(SinceFriday.Rules).ProductName(%source.productId)" nullReplacement="Unknown"/></hierarchy>
  </dimension>
  <listing name="Lines" fieldList="uid,salesOrderId,productId,quantity,value"/>
</cube>
}

}
