/// Cubes and Business KPIs of Since Friday.
Class SinceFriday.Analytics [ Abstract, Final ]
{

/// Definitions in the format of POST /api/SC/scbi/v1/kpi/definitions. The last three raise SCO issues.
XData KPIs [ MimeType = application/json ]
{
[
  {
    "name": "SinceFridaySupplierOnTime",
    "label": "Suppliers on time, against the date we asked for",
    "description": "Share of delivered shipments that arrived on or before the requested day.",
    "baseObject": "SupplyShipment", "type": "DeepSee", "status": "Active",
    "deepseeKpiSpec": {
      "namespace": "SC", "cube": "SinceFridayTrucks", "kpiMeasure": "%COUNT", "valueType": "percentage",
      "kpiConditions": ["[onRequest].[H1].[result].&[On time]"],
      "baseConditions": ["[state].[H1].[name].&[Delivered]"],
      "kpiDimensions": [
        {"name": "supplier", "label": "Supplier", "cubeDimension": "[supplier].[H1].[name]"},
        {"name": "week", "label": "Week of arrival", "cubeDimension": "[arrival].[H1].[week]"}
      ]
    }
  },
  {
    "name": "SinceFridaySupplierOnPromise",
    "label": "Suppliers on time, against the date they committed to",
    "description": "Share of delivered shipments that arrived on or before the committed day.",
    "baseObject": "SupplyShipment", "type": "DeepSee", "status": "Active",
    "deepseeKpiSpec": {
      "namespace": "SC", "cube": "SinceFridayTrucks", "kpiMeasure": "%COUNT", "valueType": "percentage",
      "kpiConditions": ["[onPromise].[H1].[result].&[On time]"],
      "baseConditions": ["[state].[H1].[name].&[Delivered]"],
      "kpiDimensions": [
        {"name": "supplier", "label": "Supplier", "cubeDimension": "[supplier].[H1].[name]"},
        {"name": "week", "label": "Week of arrival", "cubeDimension": "[arrival].[H1].[week]"}
      ]
    }
  },
  {
    "name": "SinceFridayUnshippableStock",
    "label": "Stock that cannot ship",
    "description": "Share of units on the shelf that are expired or too close to their expiry date to ship.",
    "baseObject": "ProductInventory", "type": "DeepSee", "status": "Active",
    "deepseeKpiSpec": {
      "namespace": "SC", "cube": "SinceFridayLots", "kpiMeasure": "quantity", "valueType": "percentage",
      "kpiConditions": ["[canShip].[H1].[answer].&[No]"],
      "baseConditions": [],
      "kpiDimensions": [
        {"name": "product", "label": "Item", "cubeDimension": "[product].[H1].[name]"},
        {"name": "state", "label": "State", "cubeDimension": "[state].[H1].[name]"}
      ]
    }
  },
  {
    "name": "SinceFridayLateOrders",
    "label": "Late store orders",
    "description": "Open store orders past the ship date we committed to.",
    "baseObject": "SalesOrder", "type": "DeepSee", "status": "Active",
    "deepseeKpiSpec": {
      "namespace": "SC", "cube": "SinceFridayOrders", "kpiMeasure": "%COUNT", "valueType": "raw",
      "kpiConditions": ["[state].[H1].[name].&[Late]"],
      "kpiDimensions": [
        {"name": "store", "label": "Store", "cubeDimension": "[store].[H1].[name]"},
        {"name": "readiness", "label": "Can be packed", "cubeDimension": "[readiness].[H1].[answer]"}
      ]
    }
  },
  {
    "name": "SinceFridayOrdersWaiting",
    "label": "Store orders waiting for a part",
    "description": "Open store orders that cannot be packed because a part is missing.",
    "baseObject": "SalesOrder", "type": "DeepSee", "status": "Active",
    "deepseeKpiSpec": {
      "namespace": "SC", "cube": "SinceFridayOrders", "kpiMeasure": "%COUNT", "valueType": "raw",
      "kpiConditions": ["[readiness].[H1].[answer].&[Waiting]"],
      "kpiDimensions": [
        {"name": "part", "label": "Waits for", "cubeDimension": "[waitsFor].[H1].[part]"},
        {"name": "state", "label": "State", "cubeDimension": "[state].[H1].[name]"}
      ]
    }
  },
  {
    "name": "SinceFridayRevenue",
    "label": "Revenue",
    "description": "Value of all sales order lines in the data.",
    "baseObject": "SalesOrderLine", "type": "DeepSee", "status": "Active",
    "deepseeKpiSpec": {
      "namespace": "SC", "cube": "SinceFridaySales", "kpiMeasure": "revenue", "valueType": "raw",
      "kpiConditions": [],
      "kpiDimensions": [{"name": "product", "label": "Basket", "cubeDimension": "[product].[H1].[name]"}]
    }
  },
  {
    "name": "SinceFridayTruckMissing",
    "label": "Truck missing",
    "description": "An overdue truck carries a part that store orders are waiting for.",
    "baseObject": "SupplyShipment", "type": "DeepSee", "status": "Active",
    "issueKpi": true, "defaultIssueSeverity": 1, "analysisService": "Since Friday Truck Analysis",
    "deepseeKpiSpec": {
      "namespace": "SC", "cube": "SinceFridayTrucks", "kpiMeasure": "%COUNT", "valueType": "raw",
      "kpiConditions": ["[state].[H1].[name].&[Overdue]", "[shortPart].[H1].[answer].&[Yes]"],
      "kpiDimensions": [{"name": "supplier", "label": "Supplier", "cubeDimension": "[supplier].[H1].[name]"}]
    }
  },
  {
    "name": "SinceFridayLotCrossing",
    "label": "Lot crosses the shipping line",
    "description": "A lot becomes too old to ship between two working days.",
    "baseObject": "ProductInventory", "type": "DeepSee", "status": "Active",
    "issueKpi": true, "defaultIssueSeverity": 2, "analysisService": "Since Friday Lot Analysis",
    "deepseeKpiSpec": {
      "namespace": "SC", "cube": "SinceFridayLots", "kpiMeasure": "%COUNT", "valueType": "raw",
      "kpiConditions": ["[crossing].[H1].[answer].&[Yes]"],
      "kpiDimensions": [{"name": "product", "label": "Item", "cubeDimension": "[product].[H1].[name]"}]
    }
  },
  {
    "name": "SinceFridayDampSpell",
    "label": "Damp air in the warehouse",
    "description": "The air inside is or will be humid enough to harm the stock.",
    "baseObject": "DampSpell", "type": "DeepSee", "status": "Active",
    "issueKpi": true, "defaultIssueSeverity": 1, "analysisService": "Since Friday Damp Analysis",
    "deepseeKpiSpec": {
      "namespace": "SC", "cube": "SinceFridayDamp", "kpiMeasure": "%COUNT", "valueType": "raw",
      "kpiConditions": ["[state].[H1].[name].&[Now or ahead]"],
      "kpiDimensions": [{"name": "start", "label": "Starts", "cubeDimension": "[start].[H1].[day]"}]
    }
  }
]
}

Parameter CUBES = "SinceFridayTrucks,SinceFridayLots,SinceFridayOrders,SinceFridaySales,SinceFridayDamp";

/// Build every cube from scratch. The business date is part of the facts, so this runs whenever it moves.
ClassMethod BuildCubes(cubes As %String = {..#CUBES}) As %Status
{
	for i = 1:1:$length(cubes, ",") {
		set cube = $piece(cubes, ",", i)
		set status = ##class(%DeepSee.Utils).%BuildCube(cube, 0, 0)
		if $$$ISERR(status) quit
	}
	quit status
}

ClassMethod Definitions() As %DynamicArray
{
	set xdata = ##class(%Dictionary.CompiledXData).%OpenId($classname()_"||KPIs")
	quit ##class(%DynamicAbstractObject).%FromJSON(xdata.Data)
}

/// Create the KPI definitions, or replace them when they exist.
ClassMethod RegisterKPIs() As %Status [ PublicList = (%request, %response) ]
{
	// SCO's KPI service expects the objects of a web request, also when it is called from here.
	new %request, %response
	set %request = ##class(%CSP.Request).%New(), %response = ##class(%CSP.Response).%New()
	set status = $$$OK
	set iterator = ..Definitions().%GetIterator()
	while iterator.%GetNext(.index, .definition) {
		set definition.deepseeKpiSpec.namespace = $namespace
		if ##class(SC.Core.API.KPI.KpiApiImpl).GetKpiIdByName(definition.name) '= "" {
			do ##class(SC.Core.API.KPI.KpiApiImpl).DeleteKpiDefinition(definition.name)
		}
		set answer = ##class(SC.Core.API.KPI.KpiApiImpl).CreateKpiDefinition(definition)
		if ##class(SC.Core.API.KPI.KpiApiImpl).GetKpiIdByName(definition.name) = "" {
			set status = $$$ERROR($$$GeneralError, "KPI "_definition.name_" was refused: "_answer.%ToJSON())
			quit
		}
	}
	quit status
}

}
