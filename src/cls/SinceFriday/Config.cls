/// Settings of Since Friday. Every rule that Sam might want to change is a row here, so nothing
/// is hidden in code. Read with Get, change with Set or PUT /sincefriday/api/v1/settings/{name}.
Class SinceFriday.Config Extends %Persistent [ Final ]
{

Property name As %String(MAXLEN = 64) [ Required ];

Property value As %String(MAXLEN = 512);

Property description As %String(MAXLEN = 512);

Index nameIndex On name [ IdKey, Unique ];

/// Defaults: name, value, description. The date is the snapshot date of the contest data.
XData Defaults [ MimeType = application/json ]
{
[
  ["asOf", "2026-12-11", "Business date. The supplied data stops on Friday 11 December 2026."],
  ["watchFrom", "2026-12-11", "Lots that were too old to ship before this day are known and raise no issue."],
  ["minDays", "21", "A lot needs more days than this before it expires, or it stays on the shelf. See boundary."],
  ["boundary", "skip", "What to do with a lot that has exactly that many days left: skip or ship."],
  ["horizonDays", "7", "A part counts as short when an order due within this many days waits for it."],
  ["location", "LOC-WARE-001", "The warehouse this page is about."],
  ["weatherSource", "recorded", "recorded: the stand-in container, same answer every time. live: api.open-meteo.com."],
  ["recordedUrl", "http://weather:8080/v1/forecast", "Address of the stand-in for the weather service."],
  ["liveUrl", "https://api.open-meteo.com/v1/forecast", "Address of the live weather service."],
  ["dampLimit", "65", "Humidity inside (%) from which cardboard, cookies and candy start to take up water."],
  ["dampHours", "3", "A damp spell must last this many hours before it raises an issue."],
  ["indoorTemperature", "13", "Temperature (°C) near the dock doors in winter."]
]
}

ClassMethod Get(name As %String) As %String
{
	set setting = ..%OpenId(name)
	if $isobject(setting) quit setting.value
	set default = ..FindDefault(name)
	quit $select($isobject(default): default.%Get(1), 1: "")
}

/// Change a known setting. Unknown names and values that make no sense are refused.
ClassMethod Set(name As %String, value As %String) As %Status
{
	set default = ..FindDefault(name)
	if '$isobject(default) quit $$$ERROR($$$GeneralError, "There is no setting called "_name)
	// Smallest value, largest value, whole numbers only.
	set range = $case(name, "minDays": $listbuild(0, 365, 1), "horizonDays": $listbuild(1, 60, 1), "dampLimit": $listbuild(1, 100, 0), "dampHours": $listbuild(1, 48, 1), "indoorTemperature": $listbuild(-20, 40, 0), : "")
	if range '= "", '$isvalidnum(value) || (value < $list(range, 1)) || (value > $list(range, 2)) || ($list(range, 3) && (value \ 1 '= +value)) {
		quit $$$ERROR($$$GeneralError, name_" must be a "_$select($list(range, 3): "whole ", 1: "")_"number from "_$list(range, 1)_" to "_$list(range, 2))
	}
	if name = "boundary", value '= "skip", value '= "ship" quit $$$ERROR($$$GeneralError, "boundary must be skip or ship")
	if name = "weatherSource", value '= "recorded", value '= "live" quit $$$ERROR($$$GeneralError, "weatherSource must be recorded or live")
	if (name = "asOf") || (name = "watchFrom"), $zdateh(value, 3, , , , , , , "") = "" quit $$$ERROR($$$GeneralError, name_" must be a date such as 2026-12-11")
	set setting = ..%OpenId(name)
	if '$isobject(setting) set setting = ..%New(), setting.name = name
	set setting.value = value, setting.description = default.%Get(2)
	quit setting.%Save()
}

ClassMethod Default(name As %String) As %String
{
	set default = ..FindDefault(name)
	quit $select($isobject(default): default.%Get(1), 1: "")
}

ClassMethod FindDefault(name As %String) As %DynamicArray [ Private ]
{
	set found = ""
	set iterator = ..Defaults().%GetIterator()
	while iterator.%GetNext(.index, .row) {
		if row.%Get(0) = name set found = row quit
	}
	quit found
}

ClassMethod Defaults() As %DynamicArray
{
	set xdata = ##class(%Dictionary.CompiledXData).%OpenId($classname()_"||Defaults")
	quit ##class(%DynamicAbstractObject).%FromJSON(xdata.Data)
}

/// All settings with their current values.
ClassMethod List() As %DynamicArray
{
	set result = []
	set iterator = ..Defaults().%GetIterator()
	while iterator.%GetNext(.index, .row) {
		do result.%Push({"name": (row.%Get(0)), "value": (..Get(row.%Get(0))), "default": (row.%Get(1)), "description": (row.%Get(2))})
	}
	quit result
}

}
