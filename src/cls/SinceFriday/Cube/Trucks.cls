/// Inbound shipments from suppliers. Like SCO's SupplyShipmentCube, but measured by calendar day and
/// against the business date instead of the system clock.
Class SinceFriday.Cube.Trucks Extends %DeepSee.CubeDefinition [ DependsOn = (SC.Data.SupplyShipment, SinceFriday.Rules, SinceFriday.ShortPart) ]
{

XData Cube [ XMLNamespace = "http://www.intersystems.com/deepsee" ]
{
<cube name="SinceFridayTrucks" displayName="Since Friday: inbound trucks" sourceClass="SC.Data.SupplyShipment" countMeasureName="%COUNT" defaultListing="Trucks">
  <measure name="daysLate" displayName="Days late against the requested date" aggregate="AVG" type="integer" sourceExpression="##class(SinceFriday.Clock).Day(%source.actualTimeOfArrival)-##class(SinceFriday.Clock).Day(%source.requestedTimeOfArrival)"/>
  <measure name="delivered" displayName="Delivered" aggregate="SUM" type="integer" sourceExpression="$select(%source.actualTimeOfArrival'=&quot;&quot;:1,1:0)"/>
  <measure name="onRequestCount" displayName="On the day we asked for" aggregate="SUM" type="integer" sourceExpression="##class(SinceFriday.Rules).OnTime(%source.actualTimeOfArrival,%source.requestedTimeOfArrival)=&quot;On time&quot;"/>
  <measure name="onPromiseCount" displayName="On the day they promised" aggregate="SUM" type="integer" sourceExpression="##class(SinceFriday.Rules).OnTime(%source.actualTimeOfArrival,%source.committedTimeOfArrival)=&quot;On time&quot;"/>
  <dimension name="supplier" displayName="Supplier" hasAll="false">
    <hierarchy name="H1"><level name="name" displayName="Supplier" sourceExpression="##class(SinceFriday.Rules).SupplierName(%source.supplierId)" nullReplacement="Unknown"/></hierarchy>
  </dimension>
  <dimension name="state" displayName="State" hasAll="false">
    <hierarchy name="H1"><level name="name" displayName="State" sourceExpression="##class(SinceFriday.Rules).TruckState(%source.estimatedTimeOfArrival,%source.actualTimeOfArrival)"/></hierarchy>
  </dimension>
  <dimension name="onRequest" displayName="Against the date we asked for" hasAll="false">
    <hierarchy name="H1"><level name="result" displayName="Against the date we asked for" sourceExpression="##class(SinceFriday.Rules).OnTime(%source.actualTimeOfArrival,%source.requestedTimeOfArrival)"/></hierarchy>
  </dimension>
  <dimension name="onPromise" displayName="Against the date the supplier committed to" hasAll="false">
    <hierarchy name="H1"><level name="result" displayName="Against the date the supplier committed to" sourceExpression="##class(SinceFriday.Rules).OnTime(%source.actualTimeOfArrival,%source.committedTimeOfArrival)"/></hierarchy>
  </dimension>
  <dimension name="shortPart" displayName="Carries a part orders wait for" hasAll="false">
    <hierarchy name="H1"><level name="answer" displayName="Carries a part orders wait for" sourceExpression="##class(SinceFriday.Rules).CarriesShortPart(%source.uid)"/></hierarchy>
  </dimension>
  <dimension name="arrival" displayName="Arrival" type="time" hasAll="false" sourceProperty="actualTimeOfArrival">
    <hierarchy name="H1">
      <level name="week" displayName="Week" timeFunction="WeekYear"/>
      <level name="day" displayName="Day" timeFunction="DayMonthYear"/>
    </hierarchy>
  </dimension>
  <calculatedMember name="onRequestShare" displayName="On the day we asked for (%)" dimension="MEASURES" valueExpression="100*[MEASURES].[onRequestCount]/[MEASURES].[delivered]" formatString="#.0"/>
  <calculatedMember name="onPromiseShare" displayName="On the day they promised (%)" dimension="MEASURES" valueExpression="100*[MEASURES].[onPromiseCount]/[MEASURES].[delivered]" formatString="#.0"/>
  <listing name="Trucks" fieldList="uid,supplierId,status,estimatedTimeOfArrival,requestedTimeOfArrival,committedTimeOfArrival,actualTimeOfArrival,latestCoordinate"/>
</cube>
}

}
