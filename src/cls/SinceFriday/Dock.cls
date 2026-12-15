/// Books trucks in: a receipt on SCO's shipment and the goods as new lots in SCO's inventory.
/// One row per booked truck, so a booking can be taken back.
Class SinceFriday.Dock Extends %Persistent [ Final ]
{

Property shipmentUid As %String(MAXLEN = 128) [ Required ];

/// Status of the shipment before it was booked in.
Property oldStatus As %String(MAXLEN = 64);

/// Lots this booking created.
Property lots As list Of %String(MAXLEN = 128);

/// Booked in from a dock sheet, not one by one on the page.
Property fromSheet As %Boolean [ InitialExpression = 0 ];

/// Business date on which it was booked in.
Property bookedOn As %Date [ InitialExpression = {##class(SinceFriday.Clock).Today()} ];

Index uidIndex On shipmentUid [ IdKey, Unique ];

/// Book one truck in. lines: [{"part": …, "received": …, "expires": "YYYY-MM-DD" or ""}].
/// Without lines everything on the shipment counts as received, with no expiry date yet.
/// Run SinceFriday.Shift.Refresh afterwards: one refresh serves any number of trucks.
ClassMethod Receive(uid As %String, arrived As %String = "", lines As %DynamicArray = "", fromSheet As %Boolean = 0) As %Status
{
	set status = $$$OK
	tstart
	try {
		set truck = ##class(SC.Core.Util.ScObjectUtil).getObjectByUid("SupplyShipment", uid)
		if '$isobject(truck) $$$ThrowStatus($$$ERROR($$$GeneralError, "There is no truck "_uid))
		if truck.actualTimeOfArrival '= "" $$$ThrowStatus($$$ERROR($$$GeneralError, "Truck "_$extract(uid, 1, 8)_" is booked in already"))
		set today = ##class(SinceFriday.Clock).TodayText()
		if arrived = "" set arrived = today_" 07:00:00"
		if $zdatetimeh(arrived, 3, , , , , , , , "") = "" $$$ThrowStatus($$$ERROR($$$GeneralError, "Not a date and time: "_arrived))
		if $extract(arrived, 1, 10) ] today $$$ThrowStatus($$$ERROR($$$GeneralError, "A truck cannot arrive after today, "_today))

		set booking = ..%New(), booking.shipmentUid = uid, booking.oldStatus = truck.status, booking.fromSheet = fromSheet
		if '$isobject(lines) set lines = ..LinesOf(uid)
		set iterator = lines.%GetIterator()
		while iterator.%GetNext(.index, .line) {
			set part = line.part
			&sql(SELECT COUNT(*) INTO :known FROM SC_Data.SupplyShipmentLine WHERE supplyShipmentId = :uid AND productId = :part)
			if known = 0 $$$ThrowStatus($$$ERROR($$$GeneralError, part_" is not on truck "_$extract(uid, 1, 8)))
			if '$isvalidnum(line.received) || (line.received < 0) || (line.received \ 1 '= +line.received) $$$ThrowStatus($$$ERROR($$$GeneralError, "Not a number of units: "_line.received))
			if line.expires '= "", $zdateh(line.expires, 3, , , , , , , "") = "" $$$ThrowStatus($$$ERROR($$$GeneralError, "Not a date: "_line.expires))
			continue:line.received=0
			set lot = ##class(SC.Data.ProductInventory).%New()
			set lot.uid = $extract(uid, 1, 8)_"-"_part_"-"_(index + 1)
			set lot.productId = part, lot.siteLocationId = truck.destinationLocationId
			set lot.quantity = line.received, lot.quantityUom = "Each", lot.storageDate = arrived
			set lot.locationNumber = "DOCK-00"
			if line.expires '= "" set lot.expirationDate = line.expires_" 00:00:00"
			$$$ThrowOnError(lot.%Save())
			do booking.lots.Insert(lot.uid)
		}
		set truck.actualTimeOfArrival = arrived, truck.status = "Delivered"
		$$$ThrowOnError(truck.%Save())
		$$$ThrowOnError(booking.%Save())
		tcommit
	} catch error {
		trollback
		set status = error.AsStatus()
	}
	quit status
}

ClassMethod LinesOf(uid As %String) As %DynamicArray [ Private ]
{
	set lines = []
	&sql(DECLARE load CURSOR FOR SELECT productId, quantityShipped INTO :part, :quantity FROM SC_Data.SupplyShipmentLine WHERE supplyShipmentId = :uid)
	&sql(OPEN load)
	for {
		&sql(FETCH load)
		quit:SQLCODE
		do lines.%Push({"part": (part), "received": (+quantity), "expires": ""})
	}
	&sql(CLOSE load)
	quit lines
}

/// Book in a whole dock sheet (CSV text: truck, arrived, part, received, expires). Trucks that are
/// booked in already are skipped; a mistake in one truck does not stop the others.
ClassMethod ReceiveSheet(csv As %String) As %DynamicObject
{
	set result = {"trucks": 0, "units": 0, "skipped": 0, "errors": []}
	set sheet = ##class(%DynamicAbstractObject).%FromJSON(..ReadSheet(csv))
	if $isobject(sheet.error) || (sheet.error '= "") {
		do result.errors.%Push(sheet.error)
		quit result
	}
	set iterator = sheet.trucks.%GetIterator()
	while iterator.%GetNext(.index, .truck) {
		if ..%ExistsId(truck.uid) { set result.skipped = result.skipped + 1 continue }
		set status = ..Receive(truck.uid, truck.arrived, truck.lines, 1)
		if $$$ISERR(status) { do result.errors.%Push($system.Status.GetErrorText(status)) continue }
		set result.trucks = result.trucks + 1
		set lines = truck.lines.%GetIterator()
		while lines.%GetNext(.number, .line) { set result.units = result.units + line.received }
	}
	quit result
}

/// CSV text to JSON: {"error": "", "trucks": [{"uid", "arrived", "lines": [...]}]}
ClassMethod ReadSheet(csv As %String) As %String [ Language = python, Private ]
{
    import json
    from sincefriday_docksheet import read_sheet

    return json.dumps(read_sheet(csv))
}

/// Take back what was booked in after the given day: the lots disappear, the trucks count as missing again.
ClassMethod Undo(after As %Integer = 0)
{
	&sql(DECLARE booked CURSOR FOR SELECT %ID INTO :id FROM SinceFriday.Dock WHERE bookedOn > :after)
	&sql(OPEN booked)
	for {
		&sql(FETCH booked)
		quit:SQLCODE
		set all(id) = ""
	}
	&sql(CLOSE booked)
	set id = ""
	for {
		set id = $order(all(id)) quit:id=""
		set booking = ..%OpenId(id)
		for i = 1:1:booking.lots.Count() {
			set lot = booking.lots.GetAt(i)
			&sql(DELETE FROM SC_Data.ProductInventory WHERE uid = :lot)
		}
		set uid = booking.shipmentUid, old = booking.oldStatus
		&sql(UPDATE SC_Data.SupplyShipment SET actualTimeOfArrival = NULL, status = :old WHERE uid = :uid)
		$$$ThrowOnError(..%DeleteId(id))
	}
}

}
