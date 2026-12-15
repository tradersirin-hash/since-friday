/// The native IRIS BI dashboard and its pivot tables, in the folder "Since Friday" of the user portal.
/// They read the same cubes as the Business KPIs. Compiling this class installs them.
Class SinceFriday.Dashboards Extends %DeepSee.UserLibrary.Container [ DependsOn = (SinceFriday.Cube.Trucks, SinceFriday.Cube.Lots, SinceFriday.Cube.Orders, SinceFriday.Cube.Sales, SinceFriday.Cube.Damp) ]
{

XData Contents [ XMLNamespace = "http://www.intersystems.com/deepsee/library" ]
{
<items>
<pivot xmlns="http://www.intersystems.com/deepsee/library" name="Suppliers on time" folderName="Since Friday" title="Who delivers on time? (% of delivered trucks)" shared="true" public="true" cubeName="SinceFridayTrucks" mdx="" listing="" showEmptyRows="false" showEmptyColumns="false">
  <rowLevel spec="[supplier].[H1].[name].Members" key="supplier"/>
  <measure spec="[Measures].[onRequestShare]" key="request"/>
  <measure spec="[Measures].[onPromiseShare]" key="promise"/>
</pivot>
<pivot xmlns="http://www.intersystems.com/deepsee/library" name="On time by week" folderName="Since Friday" title="On time by week of arrival (%)" shared="true" public="true" cubeName="SinceFridayTrucks" mdx="" listing="" showEmptyRows="false" showEmptyColumns="false">
  <filter spec="[state].[H1].[name].&amp;[Delivered]" value="" key="delivered"/>
  <rowLevel spec="[arrival].[H1].[week].Members" key="week"/>
  <measure spec="[Measures].[onRequestShare]" key="request"/>
  <measure spec="[Measures].[onPromiseShare]" key="promise"/>
</pivot>
<pivot xmlns="http://www.intersystems.com/deepsee/library" name="Missing trucks" folderName="Since Friday" title="Trucks by supplier and state, not delivered" shared="true" public="true" cubeName="SinceFridayTrucks" mdx="" listing="" showEmptyRows="false" showEmptyColumns="false">
  <rowLevel spec="[supplier].[H1].[name].Members" key="supplier"/>
  <columnLevel spec="[state].[H1].[name].&amp;[Overdue]" key="Overdue"/>
  <columnLevel spec="[state].[H1].[name].&amp;[Due today]" key="Due today"/>
  <columnLevel spec="[state].[H1].[name].&amp;[On the way]" key="On the way"/>
</pivot>
<pivot xmlns="http://www.intersystems.com/deepsee/library" name="Stock by state" folderName="Since Friday" title="What is left on the shelf? (units)" shared="true" public="true" cubeName="SinceFridayLots" mdx="" listing="" showEmptyRows="false" showEmptyColumns="false">
  <rowLevel spec="[state].[H1].[name].Members" key="state"/>
  <measure spec="[Measures].[quantity]" key="quantity"/>
</pivot>
<pivot xmlns="http://www.intersystems.com/deepsee/library" name="Stock that cannot ship" folderName="Since Friday" title="Stock that cannot ship, by item (%)" shared="true" public="true" cubeName="SinceFridayLots" mdx="" listing="" showEmptyRows="false" showEmptyColumns="false">
  <rowLevel spec="[product].[H1].[name].Members" key="product"/>
  <measure spec="[Measures].[stuckShare]" key="share"/>
  <measure spec="[Measures].[stuck]" key="stuck"/>
</pivot>
<pivot xmlns="http://www.intersystems.com/deepsee/library" name="Open orders" folderName="Since Friday" title="Open store orders by what they wait for" shared="true" public="true" cubeName="SinceFridayOrders" mdx="" listing="" showEmptyRows="false" showEmptyColumns="false">
  <rowLevel spec="[waitsFor].[H1].[part].Members" key="part"/>
  <columnLevel spec="[state].[H1].[name].&amp;[Late]" key="Late"/>
  <columnLevel spec="[state].[H1].[name].&amp;[Due today]" key="Due today"/>
  <columnLevel spec="[state].[H1].[name].&amp;[Later]" key="Later"/>
</pivot>
<pivot xmlns="http://www.intersystems.com/deepsee/library" name="Late orders by store" folderName="Since Friday" title="Late store orders" shared="true" public="true" cubeName="SinceFridayOrders" mdx="" listing="" showEmptyRows="false" showEmptyColumns="false">
  <filter spec="[state].[H1].[name].&amp;[Late]" value="" key="late"/>
  <rowLevel spec="[store].[H1].[name].Members" key="store"/>
  <columnLevel spec="[readiness].[H1].[answer].Members" key="readiness"/>
</pivot>
<pivot xmlns="http://www.intersystems.com/deepsee/library" name="Revenue by basket" folderName="Since Friday" title="Revenue by basket (USD)" shared="true" public="true" cubeName="SinceFridaySales" mdx="" listing="" showEmptyRows="false" showEmptyColumns="false">
  <rowLevel spec="[product].[H1].[name].Members" key="product"/>
  <measure spec="[Measures].[revenue]" key="revenue"/>
</pivot>
<pivot xmlns="http://www.intersystems.com/deepsee/library" name="Damp spells" folderName="Since Friday" title="Damp air inside" shared="true" public="true" cubeName="SinceFridayDamp" mdx="" listing="" showEmptyRows="false" showEmptyColumns="false">
  <rowLevel spec="[start].[H1].[day].Members" key="day"/>
  <measure spec="[Measures].[hours]" key="hours"/>
  <measure spec="[Measures].[peak]" key="peak"/>
</pivot>
<dashboard xmlns="http://www.intersystems.com/deepsee/library" name="Warehouse" folderName="Since Friday" title="CrunchCo warehouse" description="One screen: suppliers, trucks, stock, orders, revenue and damp air" keywords="" shared="true" public="true" locked="false" scheme="" worklistCount="0" snapTo="true" snapGrid="true" gridRows="10" gridCols="12" canResize="true" canModify="true">
  <widget name="Suppliers" type="pivot" subtype="barChart" title="Who delivers on time? (% of delivered trucks)" dataSource="Since Friday/Suppliers on time.pivot" homeRowL="0" homeColL="0" colSpanL="4" rowSpanL="5"/>
  <widget name="Week" type="pivot" subtype="lineChartMarkers" title="On time by week of arrival (%)" dataSource="Since Friday/On time by week.pivot" homeRowL="0" homeColL="4" colSpanL="4" rowSpanL="5"/>
  <widget name="Orders" type="pivot" subtype="barChartStacked" title="Open store orders by what they wait for" dataSource="Since Friday/Open orders.pivot" homeRowL="0" homeColL="8" colSpanL="4" rowSpanL="5"/>
  <widget name="Stock" type="pivot" subtype="pieChart" title="What is left on the shelf? (units)" dataSource="Since Friday/Stock by state.pivot" homeRowL="5" homeColL="0" colSpanL="3" rowSpanL="5"/>
  <widget name="Late" type="pivot" subtype="barChartStacked" title="Late store orders" dataSource="Since Friday/Late orders by store.pivot" homeRowL="5" homeColL="3" colSpanL="3" rowSpanL="5"/>
  <widget name="Revenue" type="pivot" subtype="barChart" title="Revenue by basket (USD)" dataSource="Since Friday/Revenue by basket.pivot" homeRowL="5" homeColL="6" colSpanL="3" rowSpanL="5"/>
  <widget name="Damp" type="pivot" subtype="pivot" title="Damp air inside" dataSource="Since Friday/Damp spells.pivot" homeRowL="5" homeColL="9" colSpanL="3" rowSpanL="5"/>
</dashboard>
</items>
}

}
