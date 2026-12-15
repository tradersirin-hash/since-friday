/// Installs Since Friday in a namespace that already has Supply Chain Orchestrator.
/// Used by the Dockerfile and by the IPM package. Safe to run again.
Class SinceFriday.Setup [ Abstract, Final ]
{

/// Everything except the contest data: SCO custom objects, cubes, KPIs, production, web applications.
ClassMethod Install() As %Status
{
	set status = $$$OK
	try {
		do ..Step("Custom SCO objects", ..RegisterObjects())
		do ..Step("Packing plan", ##class(SinceFriday.Plan).Rebuild())
		do ..Step("Analytics cubes", ##class(SinceFriday.Analytics).BuildCubes())
		do ..Step("Business KPIs", ##class(SinceFriday.Analytics).RegisterKPIs())
	} catch error {
		set status = error.AsStatus()
	}
	quit status
}

ClassMethod Step(title As %String, status As %Status) [ Private ]
{
	write !, $select($$$ISOK(status): "  ok    ", 1: "  FAIL  "), title
	if $$$ISERR(status) {
		write !, $system.Status.GetErrorText(status)
		$$$ThrowStatus(status)
	}
}

/// Gives the two custom objects their place in the SCO data API (/api/SC/scdata/v1/dampspells).
ClassMethod RegisterObjects() As %Status
{
	set status = $$$OK
	do ##class(SC.Core.API.Data.CustomObjectApiImpl).RefreshCustomDataObjectApi(.status)
	quit status
}

// ---------------------------------------------------------------- contest data

/// Load the contest data set with SCO's own loader. Two things need help, both reported in
/// intersystems-community/sco-bug-reports: BOM.csv is skipped because of its header (3), and
/// TransportMode and LatestCoordinate are dropped (57).
ClassMethod LoadContestData(directory As %String) As %Status
{
	set status = $$$OK
	try {
		set directory = ##class(%File).NormalizeDirectory(directory)
		if '##class(%File).Exists(directory_"supplyShipments.csv") {
			$$$ThrowStatus($$$ERROR($$$GeneralError, "No contest data in "_directory))
		}
		// The loader cannot run twice: every row would fail on its unique key, very slowly.
		if $$$ISOK(..CheckContestData()) quit
		$$$ThrowOnError(##class(SC.Core.Util.DataLoader).LoadData(directory))
		do ..LoadRecipes(directory_"BOM.csv")
		do ..LoadCoordinates(directory_"supplyShipments.csv")
		$$$ThrowOnError(..CheckContestData())
	} catch error {
		set status = error.AsStatus()
	}
	quit status
}

ClassMethod LoadRecipes(file As %String) [ Language = python, Private ]
{
    import csv

    import iris

    with open(file, encoding="utf-8-sig", newline="") as handle:
        for row in csv.DictReader(handle):
            iris.sql.exec(
                "INSERT OR UPDATE INTO SC_Data.BOM (uid, productId, itemId, parentItemId, quantity, unitOfMeasure, isAlternate, substituteFor) "
                "VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
                row["bomid"], row["ProductId"], row["ItemId"], row["Parent Item Id"], float(row["Quantity"]),
                row["Unit of Measure"], 1 if row["Is Alternate"].strip().upper() == "YES" else 0, row["SubstituteFor"],
            )
}

ClassMethod LoadCoordinates(file As %String) [ Language = python, Private ]
{
    import csv

    import iris

    with open(file, encoding="utf-8-sig", newline="") as handle:
        for row in csv.DictReader(handle):
            if row["LatestCoordinate"] or row["TransportMode"]:
                iris.sql.exec(
                    "UPDATE SC_Data.SupplyShipment SET latestCoordinate = ?, transportMode = ? WHERE uid = ?",
                    row["LatestCoordinate"], row["TransportMode"], row["ID"],
                )
}

/// Row counts of the data set at the pinned commit. A different count means a broken load.
ClassMethod CheckContestData() As %Status
{
	set expected = {
		"BOM": 39, "Carrier": 3, "Customer": 10, "DemandPlan": 38, "InventoryThreshold": 24, "Location": 17,
		"Product": 24, "ProductInventory": 120, "PurchaseOrder": 1510, "PurchaseOrderLine": 2974,
		"SalesOrder": 3620, "SalesOrderLine": 7161, "SalesShipment": 4204, "SalesShipmentLine": 6625,
		"Supplier": 6, "SupplyShipment": 1777, "SupplyShipmentLine": 2786
	}
	set iterator = expected.%GetIterator(), wrong = ""
	while iterator.%GetNext(.table, .rows) {
		set result = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) AS n FROM SC_Data."_table)
		do result.%Next()
		if result.n '= rows set wrong = wrong_" "_table_": "_result.n_" instead of "_rows_";"
	}
	quit $select(wrong = "": $$$OK, 1: $$$ERROR($$$GeneralError, "Contest data is incomplete."_wrong))
}

}
