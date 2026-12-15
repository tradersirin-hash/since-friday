/// IRIS BI dashboards on paper: any dashboard of this namespace as a PDF, on one sheet or on several,
/// with the widgets you choose. This is idea DPI-I-282 of the InterSystems Ideas Portal.
/// The drawing is in src/python/sincefriday_sheet.py and needs no extra package.
Class SinceFriday.Sheet [ Abstract, Final ]
{

/// Dashboards in this namespace, with the names of their widgets.
ClassMethod Dashboards() As %DynamicArray
{
	set result = []
	&sql(DECLARE boards CURSOR FOR SELECT fullName INTO :name FROM %DeepSee_UserLibrary.FolderItem WHERE fullName LIKE '%.dashboard' ORDER BY fullName)
	&sql(OPEN boards)
	for {
		&sql(FETCH boards)
		quit:SQLCODE
		set names($increment(names)) = name
	}
	&sql(CLOSE boards)
	for i = 1:1:$get(names) {
		set board = ##class(%DeepSee.UserLibrary.Utils).%OpenFolderItem(names(i), .status)
		continue:'$isobject(board)
		set entry = {"name": ($piece(names(i), ".dashboard")), "title": ($select(board.title = "": board.name, 1: board.title)), "widgets": []}
		for j = 1:1:board.widgets.Count() {
			set widget = board.widgets.GetAt(j)
			if ..Kind(widget) '= "empty" do entry.widgets.%Push({"name": (widget.name), "title": (..Title(widget))})
		}
		do result.%Push(entry)
	}
	quit result
}

/// Print one or more dashboards: names is "Since Friday/Warehouse,…".
/// layout "screen" puts a dashboard on one sheet as it is on screen, "pages" gives every widget a sheet
/// with all its numbers. sheets "Suppliers,Week;Stock" puts the widgets you name on the sheets you want.
ClassMethod Print(names As %String, layout As %String = "screen", sheets As %String = "", paper As %String = "a4", orientation As %String = "landscape", Output stream As %Stream.TmpBinary) As %Status
{
	set stream = ""
	if '$listfind($listbuild("screen", "pages"), layout) quit $$$ERROR($$$GeneralError, "layout is screen or pages")
	if '$listfind($listbuild("landscape", "portrait"), orientation) quit $$$ERROR($$$GeneralError, "orientation is landscape or portrait")
	$$$QuitOnError(..CheckPaper(paper))
	set request = ..Request(), request.layout = layout, request.paper = paper, request.orientation = orientation
	for i = 1:1:$length(names, ",") {
		set name = $zstrip($piece(names, ",", i), "<>W"), board = ..Dashboard(name)
		if '$isobject(board) quit
		do request.dashboards.%Push(board)
	}
	if '$isobject(board) quit $$$ERROR($$$GeneralError, "There is no dashboard """_name_"""")
	set request.title = $select(request.dashboards.%Size() = 1: board.title, 1: "Dashboards")
	if sheets '= "" {
		set request.sheets = [], iterator = request.dashboards.%GetIterator()
		while iterator.%GetNext(.index, .board) {
			set widgets = board.widgets.%GetIterator()
			while widgets.%GetNext(.number, .widget) { set known($zconvert(widget.name, "L")) = "" }
		}
		for i = 1:1:$length(sheets, ";") {
			set sheet = [], text = $piece(sheets, ";", i)
			for j = 1:1:$length(text, ",") {
				set name = $zstrip($piece(text, ",", j), "<>W") continue:name=""
				if '$data(known($zconvert(name, "L"))) set unknown = name
				do sheet.%Push(name)
			}
			if sheet.%Size() do request.sheets.%Push(sheet)
		}
		if $data(unknown) quit $$$ERROR($$$GeneralError, "There is no widget """_unknown_""" on this dashboard")
		if 'request.sheets.%Size() quit $$$ERROR($$$GeneralError, "sheets names no widget, try sheets=Suppliers,Week;Stock")
	}
	quit ..Draw("dashboards", request, .stream)
}

/// The handover for the clipboard: what changed, with a box to tick for every open problem, then the dashboard.
ClassMethod Handover(paper As %String = "a4", Output stream As %Stream.TmpBinary) As %Status
{
	set stream = ""
	$$$QuitOnError(..CheckPaper(paper))
	set page = ##class(SinceFriday.Handover).Today(), request = ..Request()
	set request.paper = paper, request.title = "Handover, "_page.day.name_" "_page.day.short
	set request.headline = page.headline, request.tiles = ..Tiles(page), request.groups = {}
	for group = "new", "worse", "open", "cleared", "done" {
		set lines = [], iterator = page.changes.%Get(group).%GetIterator()
		while iterator.%GetNext(.index, .issue) {
			do lines.%Push({"title": (issue.title), "detail": (issue.detail), "why": ($zstrip(issue.why_" "_issue.note, "<>W")), "todo": (issue.analysis.recommendation)})
		}
		do request.groups.%Set(group, lines)
	}
	set board = ..Dashboard("Since Friday/Warehouse")
	if $isobject(board) do request.dashboards.%Push(board)
	quit ..Draw("handover", request, .stream)
}

ClassMethod CheckPaper(paper As %String) As %Status [ Private ]
{
	quit $select($listfind($listbuild("a4", "a3", "letter"), paper): $$$OK, 1: $$$ERROR($$$GeneralError, "paper is a4, a3 or letter"))
}

ClassMethod Tiles(page As %DynamicObject) As %DynamicArray [ Private ]
{
	set now = page.numbers, then = page.before, known = $isobject(then)
	set day = $select($isobject(page.previous): page.previous.name, 1: "")
	set blocked = now.dueNow.whole - now.dueNow.part
	set tiles = []
	do tiles.%Push(..Tile("Due by today, ready to pack", now.dueNow.part_" of "_now.dueNow.whole, blocked, $select(known: then.dueNow.whole - then.dueNow.part, 1: ""), " could not be packed", day))
	do tiles.%Push(..Tile("Late store orders", now.lateOrders.value, now.lateOrders.value, $select(known: then.lateOrders.value, 1: ""), "", day))
	do tiles.%Push(..Tile("Open orders waiting for a part", now.waitingOrders.value, now.waitingOrders.value, $select(known: then.waitingOrders.value, 1: ""), "", day))
	do tiles.%Push(..Tile("Stock that cannot ship", $fnumber(now.unshippable.value, "", 1)_"%", now.unshippable.value, $select(known: then.unshippable.value, 1: ""), "%", day))
	do tiles.%Push({"name": "Suppliers on time", "value": ($fnumber(now.onTime.value, "", 1)_"%"), "was": ($fnumber(now.onPromise.value, "", 1)_"% against their promise"), "mood": ""})
	quit tiles
}

ClassMethod Tile(name As %String, value As %String, now As %Numeric, then As %Numeric, unit As %String, day As %String) As %DynamicObject [ Private ]
{
	set was = $select(then = "": "", now = then: "same as on "_day, 1: then_unit_" on "_day)
	quit {"name": (name), "value": (value), "was": (was), "mood": ($select(then = "": "", now > then: "bad", now < then: "good", 1: ""))}
}

ClassMethod Request() As %DynamicObject [ Private ]
{
	set today = ##class(SinceFriday.Clock).Today()
	quit {"title": "", "dashboards": [], "asOf": ("As of "_$zdate(today, 3)), "printed": ("Printed "_$zdatetime($horolog, 3, 2)_", namespace "_$namespace)}
}

ClassMethod Draw(what As %String, request As %DynamicObject, Output stream As %Stream.TmpBinary) As %Status [ Private ]
{
	set status = $$$OK, stream = ##class(%Stream.TmpBinary).%New()
	try {
		set text = ##class(%Stream.TmpCharacter).%New()
		do request.%ToJSON(text)
		do ..Python(what, text, stream)
	} catch error {
		set status = error.AsStatus(), stream = ""
	}
	quit status
}

ClassMethod Python(what As %String, request As %Stream.TmpCharacter, stream As %Stream.TmpBinary) [ Language = python, Private ]
{
	import json
	import sincefriday_sheet
	parts = []
	request.Rewind()
	while not request.AtEnd:
		parts.append(request.Read(30000))
	pdf = getattr(sincefriday_sheet, what)(json.loads("".join(parts)))
	for start in range(0, len(pdf), 30000):
		stream.Write(pdf[start:start + 30000])
}

// ---------------------------------------------------------------- reading a dashboard

/// Title and widgets with their data, or "" when there is no such dashboard.
ClassMethod Dashboard(name As %String) As %DynamicObject
{
	set name = $piece(name, ".dashboard")
	if name = "" quit ""
	set board = ##class(%DeepSee.UserLibrary.Utils).%OpenFolderItem(name_".dashboard", .status)
	if '$isobject(board) quit ""
	set result = {"name": (name), "title": ($select(board.title = "": board.name, 1: board.title)), "widgets": []}
	for i = 1:1:board.widgets.Count() { do result.widgets.%Push(..Widget(board.widgets.GetAt(i))) }
	quit result
}

ClassMethod Widget(widget As %DeepSee.Dashboard.Widget) As %DynamicObject [ Private ]
{
	set result = {"name": (widget.name), "title": (..Title(widget)), "kind": (..Kind(widget)), "columns": [], "decimals": [], "rows": []}
	set result.box = [(+widget.homeRowL), (+widget.homeColL), ($select(widget.rowSpanL > 0: +widget.rowSpanL, 1: 1)), ($select(widget.colSpanL > 0: +widget.colSpanL, 1: 1))]
	if result.kind = "empty" quit result
	try {
		set type = $zconvert($piece(widget.dataSource, ".", *), "L")
		if type = "pivot" { do ..FromPivot(widget.dataSource, result) }
		elseif type = "kpi" { do ..FromKPI(widget, result) }
		else { set result.error = "This data source cannot be printed: "_widget.dataSource }
	} catch error {
		set result.error = $system.Status.GetErrorText(error.AsStatus())
	}
	quit result
}

ClassMethod Title(widget As %DeepSee.Dashboard.Widget) As %String [ Private ]
{
	if widget.title '= "" quit widget.title
	set pivot = ""
	if widget.dataSource [ ".pivot" set pivot = ##class(%DeepSee.UserLibrary.Utils).%OpenFolderItem(widget.dataSource)
	if $isobject(pivot), pivot.title '= "" quit pivot.title
	quit $select(widget.dataSource = "": widget.name, 1: $piece($piece(widget.dataSource, "/", *), ".", 1))
}

/// How to draw it: the many chart types of IRIS BI brought down to the ones that work on paper.
ClassMethod Kind(widget As %DeepSee.Dashboard.Widget) As %String [ Private ]
{
	if widget.dataSource = "" quit "empty"
	set type = $zconvert(widget.subtype, "L")
	if (type [ "pie") || (type [ "donut") quit "pie"
	if type [ "bar" quit $select(type [ "stacked": "stacked", 1: "bars")
	if type [ "column" quit $select(type [ "stacked": "stacked", 1: "columns")
	if (type [ "line") || (type [ "combo") || (type [ "area") || (type [ "time") quit "lines"
	quit "table"
}

ClassMethod FromPivot(source As %String, result As %DynamicObject) [ Private ]
{
	set answer = ##class(%DeepSee.Utils).%GetResultSetFromPivot(source, .status, 1)
	$$$ThrowOnError(status)
	if '$isobject(answer) quit
	set columns = answer.%GetAxisSize(1), rows = answer.%GetAxisSize(2)
	for c = 1:1:columns {
		do ..Label(answer, 1, c, .label, .format)
		do result.columns.%Push(label)
		// "#,##0.00;" has two decimals.
		set part = $piece($piece(format, ";"), ".", 2)
		do result.decimals.%Push($length($translate(part, $translate(part, "0#"))))
	}
	set total = (rows = 0) && (columns > 0)
	if total set rows = 1
	for r = 1:1:rows {
		if total { set label = "Total" } else { do ..Label(answer, 2, r, .label) }
		set row = {"label": (label), "values": []}
		for c = 1:1:columns { do ..Push(row.values, answer.%GetOrdinalValue(c, r)) }
		do result.rows.%Push(row)
	}
}

/// Nested levels become one label: "Late, Candy Canes".
ClassMethod Label(answer As %DeepSee.ResultSet, axis As %Integer, position As %Integer, Output text As %String, Output format As %String) [ Private ]
{
	do answer.%GetOrdinalLabel(.label, axis, position, .format)
	set text = "", node = "", format = $get(format)
	for {
		set node = $order(label(node)) quit:node=""
		if $get(label(node)) '= "" set text = text_$select(text = "": "", 1: ", ")_label(node)
	}
}

ClassMethod Push(values As %DynamicArray, value As %String) [ Private ]
{
	if value = "" { do values.%Push("", "null") }
	elseif $isvalidnum(value) { do values.%Push(+value, "number") }
	else { do values.%Push(value, "string") }
}

/// A KPI class: its properties are the columns, or the ones the widget names. A first column with text
/// becomes the label of the row.
ClassMethod FromKPI(widget As %DeepSee.Dashboard.Widget, result As %DynamicObject) [ Private ]
{
	set class = ##class(%DeepSee.Utils).%GetKPIClass(widget.dataSource)
	// Without rights on the class dictionary IRIS finds nothing. Most KPIs are named after their class.
	if class = "" set class = $translate($piece(widget.dataSource, ".kpi"), "/", ".")
	if '$classmethod("%Dictionary.CompiledClass", "%ExistsId", class) || '$classmethod(class, "%Extends", "%DeepSee.AbstractKPI") $$$ThrowStatus($$$ERROR($$$GeneralError, "There is no KPI "_widget.dataSource))
	set list = ""
	for i = 1:1:widget.dataProperties.Count() { set list = list_$listbuild(widget.dataProperties.GetAt(i).dataValue) }
	if list = "" {
		$$$ThrowOnError($classmethod(class, "%GetKPIPropertyInfo", .properties))
		set i = ""
		for { set i = $order(properties(i), 1, name) quit:i=""  set list = list_$listbuild(name) }
	}
	$$$ThrowOnError($classmethod(class, "%GetKPIValueArray", widget.dataSource, .values, list))
	set row = $order(values("")), named = 0
	if row '= "" set first = $listget(values(row), 1), named = (first '= "") && '$isvalidnum(first)
	for i = 1 + named:1:$listlength(list) { do result.columns.%Push($listget(list, i)), result.decimals.%Push("", "null") }
	for {
		quit:row=""
		set line = {"label": ($select(named: $listget(values(row), 1), 1: row)), "values": []}
		for i = 1 + named:1:$listlength(list) { do ..Push(line.values, $listget(values(row), i)) }
		do result.rows.%Push(line)
		set row = $order(values(row))
	}
}

}
