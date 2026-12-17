/// Installs Since Friday in a namespace that already has Supply Chain Orchestrator.
/// Used by the Dockerfile and by the IPM package. Safe to run again.
Class SinceFriday.Setup [ Abstract, Final ]
{

/// Folder with data/, ubl/ and web/. The IPM package keeps them in another place than the container.
ClassMethod Folder(name As %String) As %String
{
	quit $get(^SinceFriday.Folder, "/opt/sincefriday/")_name_"/"
}

/// Everything except the contest data: own data, SCO custom objects, cubes, KPIs, production.
ClassMethod Install(folder As %String = "") As %Status
{
	set status = $$$OK
	try {
		if folder '= "" set ^SinceFriday.Folder = ##class(%File).NormalizeDirectory(folder)
		$$$ThrowOnError(..CheckContestData())
		// SCO's own task would raise the first issues before the cubes are complete. Start turns it on again.
		do ##class(SinceFriday.Shift).PauseMasterTask()
		do ..Step("Zones, care limits and bins", ..LoadOwnData(..Folder("data")))
		do ..Step("Custom SCO objects", ..RegisterObjects())
		do ..Step("Packing plan", ##class(SinceFriday.Plan).Rebuild())
		do ..Step("Analytics cubes", ##class(SinceFriday.Analytics).BuildCubes())
		do ..Step("Business KPIs", ##class(SinceFriday.Analytics).RegisterKPIs())
		do ..Step("Encrypted connection to the live weather service", ..CreateSSLConfiguration())
		do ..Step("Weather and analysis in the SCO production", ..ExtendProduction())
		do ..Step("Web page and API", ..CreateWebApplications())
	} catch error {
		set status = error.AsStatus()
	}
	quit status
}

/// What the IPM package calls, on an SCO that runs already.
ClassMethod InstallPackage(folder As %String) As %Status
{
	set ^SinceFriday.Folder = ##class(%File).NormalizeDirectory(folder)
	if $$$ISOK(..CheckContestData()) quit ..Begin()
	write !, "Since Friday is installed, but the contest data is not loaded completely."
	write !, "Give it the folder with the CSV files, as this server sees it:"
	write !, "  do $system.Status.DisplayError(##class(SinceFriday.Setup).Begin(""/path/to/dataset/""))", !
	quit $$$OK
}

/// Load the contest data if a folder is given, set everything up and open the first day.
/// There is no stand-in for the weather service here, so the weather comes live from Open-Meteo.
ClassMethod Begin(dataset As %String = "") As %Status
{
	if dataset '= "" $$$QuitOnError(..LoadContestData(dataset))
	$$$QuitOnError(##class(SinceFriday.Config).Set("weatherSource", "live"))
	$$$QuitOnError(..Install())
	// Unlike our container, this server may listen to the whole network: ask for an IRIS user.
	$$$QuitOnError(..CreateWebApplications(1))
	quit ..Start()
}

/// Runs when the container starts. The first time it opens the first working day, which fetches the
/// weather and lets SCO raise its issues; later starts leave everything as it was.
ClassMethod Start() As %Status
{
	if $system.Util.GetEnviron("SF_LOGIN") = 1 do ..CreateWebApplications(1)
	if $get(^SinceFriday.Ready) {
		do ##class(SinceFriday.Shift).ResumeMasterTask()
		quit $$$OK
	}
	// Production and weather stand-in start at the same time as we do.
	for i = 1:1:20 {
		if ##class(Ens.Director).IsProductionRunning(), $$$ISOK(##class(SinceFriday.Weather.Service).Now()) quit
		hang 1
	}
	set status = ##class(SinceFriday.Shift).MoveTo(##class(SinceFriday.Clock).TodayText())
	if $$$ISOK(status) set ^SinceFriday.Ready = 1
	write !, $select($$$ISOK(status): "Since Friday is ready", 1: $system.Status.GetErrorText(status)), !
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

/// Only used with weatherSource = live. The certificate of the service is checked.
ClassMethod CreateSSLConfiguration() As %Status
{
	new $namespace
	set $namespace = "%SYS"
	if ##class(Security.SSLConfigs).Exists("SinceFriday") quit $$$OK
	set properties("CAFile") = "%OSCertificateStore", properties("VerifyPeer") = 1, properties("Enabled") = 1
	set properties("Description") = "Since Friday: live weather from api.open-meteo.com"
	quit ##class(Security.SSLConfigs).Create("SinceFriday", .properties)
}

/// Resources of the role our web pages run with, besides the database of this namespace.
Parameter RESOURCES = "%DB_IRISSYS:R,%DB_IRISLIB:R,%DB_ENSLIB:R,%DB_IRISTEMP:RW,%Admin_Task:U,%Development:U,%Ens_ConfigItemRun:U,%Ens_ProductionRun:U,%DeepSee_Admin:U";

/// The page at /sincefriday/ and the API at /sincefriday/api. They open without a login, because the
/// container only listens on this computer; with login = 1 they ask for an IRIS user. Either way the
/// code runs with the role SinceFriday, not with %All.
ClassMethod CreateWebApplications(login As %Boolean = 0) As %Status
{
	set namespace = $namespace, status = $$$OK
	set directory = $piece(##class(%SYS.Namespace).GetGlobalDest(namespace, "SinceFriday.ConfigD"), "^", 2)
	new $namespace
	try {
		set $namespace = "%SYS"
		set resource = ##class(SYS.Database).%OpenId(directory).ResourceName
		set resources = $select(resource = "": "%DB_%DEFAULT", 1: resource)_":RW,"_..#RESOURCES
		if ##class(Security.Roles).Exists("SinceFriday") $$$ThrowOnError(##class(Security.Roles).Delete("SinceFriday"))
		$$$ThrowOnError(##class(Security.Roles).Create("SinceFriday", "Web pages of Since Friday", resources))

		kill page
		set page("NameSpace") = namespace, page("Enabled") = 1, page("MatchRoles") = ":SinceFriday"
		// 64 is no login, 32 is an IRIS user name and password.
		set page("AutheEnabled") = $select(login: 32, 1: 64), page("CookiePath") = "/sincefriday/"
		merge api = page
		set page("DispatchClass") = "SinceFriday.Web", page("Description") = "Since Friday: the page"
		set api("DispatchClass") = "SinceFriday.API", api("Description") = "Since Friday: the API"
		if ##class(Security.Applications).Exists("/sincefriday") $$$ThrowOnError(##class(Security.Applications).Delete("/sincefriday"))
		if ##class(Security.Applications).Exists("/sincefriday/api") $$$ThrowOnError(##class(Security.Applications).Delete("/sincefriday/api"))
		$$$ThrowOnError(##class(Security.Applications).Create("/sincefriday", .page))
		$$$ThrowOnError(##class(Security.Applications).Create("/sincefriday/api", .api))
		set $namespace = namespace
		do ..GrantTables()
	} catch error {
		set status = error.AsStatus()
	}
	quit status
}

/// SQL rights of the role: read SCO's data, change only what this project writes.
ClassMethod GrantTables() [ Private ]
{
	for schema = "SC_Data", "SC_Core_Data_Internal", "SC_Core_Analytics_KPI" { do ..Grant("SELECT ON SCHEMA "_schema) }
	for schema = "SinceFriday", "SinceFriday_UBL" { do ..Grant("SELECT, INSERT, UPDATE, DELETE ON SCHEMA "_schema) }
	// Before SCO starts an analysis it checks whether somebody is working on the issue in a workflow.
	do ..Grant("SELECT ON EnsLib_Workflow.TaskResponse")
	// SCO finds the records behind a KPI in the fact tables of the cubes.
	for cube = "Trucks", "Lots", "Orders", "Sales", "Damp" { do ..Grant("SELECT ON SCHEMA SinceFriday_Cube_"_cube) }
	for table = "Issue", "DampSpell", "HumidityReading", "ProductInventory", "SupplyShipment", "SupplyShipmentLine" {
		do ..Grant("INSERT, UPDATE, DELETE ON SC_Data."_table)
	}
	do ..Grant("INSERT, UPDATE, DELETE ON SCHEMA SC_Core_Data_Internal")
}

ClassMethod Grant(privilege As %String) [ Private ]
{
	set result = ##class(%SQL.Statement).%ExecDirect(, "GRANT "_privilege_" TO SinceFriday")
	if result.%SQLCODE < 0 $$$ThrowStatus($$$ERROR($$$SQLError, result.%SQLCODE, privilege_": "_result.%Message))
}

/// Items we add to SCO's default production: name, class, settings of the adapter. A path that starts
/// with "ubl/" is below our own folder. Items that only our own code calls need no job of their own.
XData ProductionItems [ MimeType = application/json ]
{
[
  ["Since Friday Weather", "SinceFriday.Weather.Service", {"CallInterval": 3600}],
  ["Since Friday Weather Process", "SinceFriday.Weather.Process"],
  ["Since Friday Truck Analysis", "SinceFriday.Analysis.Truck"],
  ["Since Friday Lot Analysis", "SinceFriday.Analysis.Lot"],
  ["Since Friday Damp Analysis", "SinceFriday.Analysis.Damp"],
  ["Since Friday UBL Files", "SinceFriday.UBL.FileService", {"FilePath": "ubl/in/", "FileSpec": "*.xml", "Charset": "Binary"}],
  ["Since Friday UBL API", "SinceFriday.UBL.Service"],
  ["Since Friday UBL Trucks", "SinceFriday.UBL.Process"],
  ["Since Friday UBL Receipts", "SinceFriday.UBL.FileOperation", {"FilePath": "ubl/out/", "Charset": "Binary", "Overwrite": 1}]
]
}

/// Add our items to SCO's default production in one go. SCO's own AddBusinessItem restarts the
/// production after every single item, and quick restarts in a row can leave it half stopped.
ClassMethod ExtendProduction() As %Status
{
	set status = $$$OK
	try {
		set name = "SC.Core.BP.SCDefaultProduction"
		set production = ##class(Ens.Config.Production).%OpenId(name)
		if '$isobject(production) $$$ThrowStatus($$$ERROR($$$GeneralError, "Production "_name_" is missing"))
		for folder = "in", "out", "refused" {
			set path = ##class(SinceFriday.UBL.Service).Folder(folder)
			if '##class(%File).DirectoryExists(path), '##class(%File).CreateDirectoryChain(path) $$$ThrowStatus($$$ERROR($$$GeneralError, "Cannot make the folder "_path))
		}
		set xdata = ##class(%Dictionary.CompiledXData).%OpenId($classname()_"||ProductionItems")
		set iterator = ##class(%DynamicAbstractObject).%FromJSON(xdata.Data).%GetIterator()
		while iterator.%GetNext(.index, .row) {
			set item = production.FindItemByConfigName(row.%Get(0))
			if '$isobject(item) {
				set item = ##class(Ens.Config.Item).%New()
				set item.Name = row.%Get(0)
				do production.Items.Insert(item)
			}
			set item.ClassName = row.%Get(1), item.Category = "Since Friday", item.Enabled = 1
			set item.PoolSize = $select(row.%Get(1) = "SinceFriday.UBL.Service": 0, 1: 1)
			continue:'$isobject(row.%Get(2))
			do item.Settings.Clear()
			set settings = row.%Get(2).%GetIterator()
			while settings.%GetNext(.name, .value) {
				set setting = ##class(Ens.Config.Setting).%New()
				set setting.Target = "Adapter", setting.Name = name
				set setting.Value = $select($extract(value, 1, 4) = "ubl/": ..Folder("ubl")_$extract(value, 5, *), 1: value)
				do item.Settings.Insert(setting)
			}
		}
		$$$ThrowOnError(production.%Save())
		$$$ThrowOnError(production.SaveToClass())
		// Starting a new item ends every open transaction. IPM installs in one and wants to end it itself.
		set level = $tlevel
		if ##class(Ens.Director).IsProductionRunning() $$$ThrowOnError(##class(Ens.Director).UpdateProduction(30))
		while $tlevel < level { tstart }
	} catch error {
		set status = error.AsStatus()
	}
	quit status
}

// ---------------------------------------------------------------- own data

/// Load zones, care limits and the bin of every lot. Safe to run again after a file changed.
ClassMethod LoadOwnData(directory As %String) As %Status
{
	set status = $$$OK
	try {
		set directory = ##class(%File).NormalizeDirectory(directory)
		do ..LoadOwnFiles(directory)
	} catch error {
		set status = error.AsStatus()
	}
	quit status
}

ClassMethod LoadOwnFiles(directory As %String) [ Language = python, Private ]
{
    import csv
    from pathlib import Path

    import iris

    def rows(name):
        with open(Path(directory) / name, encoding="utf-8-sig", newline="") as handle:
            yield from csv.DictReader(handle)

    for row in rows("zones.csv"):
        iris.sql.exec(
            "INSERT OR UPDATE INTO SinceFriday.Zone (code, name, outsideAir, note) VALUES (?, ?, ?, ?)",
            row["zone"], row["name"], 1 if row["outside_air"] == "yes" else 0, row["note"],
        )
    for row in rows("care.csv"):
        iris.sql.exec(
            "INSERT OR UPDATE INTO SinceFriday.Care (productId, maxHumidity, effect) VALUES (?, ?, ?)",
            row["part"], float(row["max_humidity"]), row["above_it"],
        )
    for row in rows("putaway.csv"):
        iris.sql.exec("UPDATE SC_Data.ProductInventory SET locationNumber = ? WHERE uid = ?", row["bin"], row["lot"])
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
		if $$$ISOK(..CheckContestData()) quit
		do ##class(SinceFriday.Shift).PauseMasterTask()
		// The loader cannot run twice: every row would fail on its unique key, very slowly.
		&sql(SELECT COUNT(*) INTO :loaded FROM SC_Data.SalesOrder)
		if loaded = 0 $$$ThrowOnError(##class(SC.Core.Util.DataLoader).LoadData(directory))
		do ..LoadRecipes(directory_"BOM.csv")
		do ..LoadCoordinates(directory_"supplyShipments.csv")
		$$$ThrowOnError(..CheckContestData())
		// SCO's minute task now fills SCO's own cubes, which takes half a minute the first time. Nobody
		// should have to wait for that on the page.
		set start = $zhorolog
		$$$ThrowOnError(##class(SC.Tasks.MasterTask).%New().OnTask())
		write !, "SCO has read the new data in ", $number($zhorolog - start, 1), " s", !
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

/// Row counts of the data set at the pinned commit. A different count means a broken load. What came in
/// through this app since then does not count, so a newer version can be installed on a system in use.
ClassMethod CheckContestData() As %Status
{
	set expected = {
		"BOM": 39, "Carrier": 3, "Customer": 10, "DemandPlan": 38, "InventoryThreshold": 24, "Location": 17,
		"Product": 24, "ProductInventory": 120, "PurchaseOrder": 1510, "PurchaseOrderLine": 2974,
		"SalesOrder": 3620, "SalesOrderLine": 7161, "SalesShipment": 4204, "SalesShipmentLine": 6625,
		"Supplier": 6, "SupplyShipment": 1777, "SupplyShipmentLine": 2786
	}
	&sql(SELECT COUNT(*) INTO :own("SupplyShipment") FROM SinceFriday_UBL.DespatchAdvice)
	&sql(SELECT COUNT(*) INTO :own("SupplyShipmentLine") FROM SC_Data.SupplyShipmentLine WHERE supplyShipmentId IN (SELECT truckUid FROM SinceFriday_UBL.DespatchAdvice))
	&sql(SELECT SUM($LISTLENGTH(lots)) INTO :own("ProductInventory") FROM SinceFriday.Dock)
	set iterator = expected.%GetIterator(), wrong = ""
	while iterator.%GetNext(.table, .rows) {
		set result = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) AS n FROM SC_Data."_table)
		do result.%Next()
		set found = result.n - $get(own(table))
		if found '= rows set wrong = wrong_" "_table_": "_found_" instead of "_rows_";"
	}
	quit $select(wrong = "": $$$OK, 1: $$$ERROR($$$GeneralError, "Contest data is incomplete."_wrong))
}

}
