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

/// JSON: what came, line by line. The receipt for the supplier is written from it. Stays the last
/// property: IRIS stores them in this order, and bookings of version 1.0.0 have to stay readable.
Property receipt As %Stream.GlobalCharacter;

Index uidIndex On shipmentUid [ IdKey, Unique ];

/// Book one truck in. lines: [{"part": …, "received": …, "expires": "YYYY-MM-DD" or ""}], and if you
/// have them "line" (number of the line on the shipment), "lotNumber", "rejected" and "reason".
/// received is what came off the truck, rejected how much of that goes back; the rest becomes stock.
/// What is not said about a lot comes from the DespatchAdvice, when there is one. Without lines
/// everything on the shipment counts as received.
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
		set receipt = {"lines": (..Expected(uid))}
		if '$isobject(lines) set lines = ..Everything(receipt.lines)
		set iterator = lines.%GetIterator()
		while iterator.%GetNext(.index, .line) {
			set expected = ..Match(receipt.lines, line, .used)
			if '$isobject(expected) $$$ThrowStatus($$$ERROR($$$GeneralError, $select(line.part '= "": line.part, 1: "Line "_line.line)_" is not on truck "_$extract(uid, 1, 8)))
			set received = ..Units(line.received), rejected = $select(line.rejected = "": 0, 1: ..Units(line.rejected))
			if rejected > received $$$ThrowStatus($$$ERROR($$$GeneralError, "Only "_received_" came, so "_rejected_" cannot go back"))
			if rejected > 0, $zstrip(line.reason, "<>W") = "" $$$ThrowStatus($$$ERROR($$$GeneralError, "Say why "_rejected_" x "_##class(SinceFriday.Rules).ProductName(expected.part)_" go back. The supplier reads it on the receipt"))
			set expires = $select(line.%IsDefined("expires"): line.expires, 1: expected.expires)
			if expires '= "", $zdateh(expires, 3, , , , , , , "") = "" $$$ThrowStatus($$$ERROR($$$GeneralError, "Not a date: "_expires))
			set lotNumber = $extract($select(line.%IsDefined("lotNumber"): line.lotNumber, 1: expected.lotNumber), 1, 128)
			do expected.%Set("received", expected.received + received, "number"), expected.%Set("rejected", expected.rejected + rejected, "number")
			if rejected > 0 set expected.reason = expected.reason_$select(expected.reason = "": "", 1: "; ")_$extract($zstrip(line.reason, "<>W"), 1, 500)
			continue:received=0
			do expected.lots.%Push({"lotNumber": (lotNumber), "expires": (expires)})
			continue:received=rejected
			set lot = ##class(SC.Data.ProductInventory).%New()
			set lot.uid = $extract(uid, 1, 8)_"-"_expected.part_"-"_(index + 1)
			set lot.productId = expected.part, lot.siteLocationId = truck.destinationLocationId, lot.lotNumber = lotNumber
			set lot.quantity = received - rejected, lot.quantityUom = "Each", lot.storageDate = arrived
			set lot.locationNumber = "DOCK-00"
			if expires '= "" set lot.expirationDate = expires_" 00:00:00"
			$$$ThrowOnError(lot.%Save())
			do booking.lots.Insert(lot.uid)
		}
		set truck.actualTimeOfArrival = arrived, truck.status = "Delivered"
		$$$ThrowOnError(truck.%Save())
		do receipt.%ToJSON(booking.receipt)
		$$$ThrowOnError(booking.%Save())
		tcommit
	} catch error {
		trollback
		set status = error.AsStatus()
	}
	// The goods are in, whether or not the production can pass the receipt on right now.
	if $$$ISOK(status) do ##class(SinceFriday.UBL.Service).SendReceipt(uid)
	quit status
}

/// The lines of a shipment before anything is counted, with what the supplier said about them.
ClassMethod Expected(uid As %String) As %DynamicArray [ Private ]
{
	set lines = [], told = {}, advice = ##class(SinceFriday.UBL.DespatchAdvice).ContentOf(uid)
	if $isobject(advice) {
		set iterator = advice.lines.%GetIterator()
		while iterator.%GetNext(.index, .line) { do told.%Set(line.line, line) }
	}
	&sql(DECLARE load CURSOR FOR SELECT lineNumber, productId, quantityShipped, purchaseOrderId, purchaseOrderLineNumber
		INTO :number, :part, :quantity, :order, :orderLine FROM SC_Data.SupplyShipmentLine WHERE supplyShipmentId = :uid ORDER BY %ID)
	&sql(OPEN load)
	for {
		&sql(FETCH load)
		quit:SQLCODE
		set line = {"line": (number), "part": (part), "shipped": (+quantity), "received": 0, "rejected": 0, "reason": "", "lots": [], "order": (order), "orderLine": (orderLine)}
		set said = told.%Get(number)
		for name = "lotNumber", "expires", "unit", "despatchLine" { do line.%Set(name, $select($isobject(said): said.%Get(name), 1: "")) }
		if $isobject(said), order = "" set line.order = said.order, line.orderLine = said.orderLine
		do lines.%Push(line)
	}
	&sql(CLOSE load)
	quit lines
}

ClassMethod Everything(expected As %DynamicArray) As %DynamicArray [ Private ]
{
	set lines = [], iterator = expected.%GetIterator()
	while iterator.%GetNext(.index, .line) { do lines.%Push({"line": (line.line), "part": (line.part), "received": (line.shipped)}) }
	quit lines
}

/// Line of the shipment that a counted line belongs to: by its number, otherwise the first one with this
/// part that nobody counted yet. A part that was counted before is one more lot of the same line.
ClassMethod Match(expected As %DynamicArray, line As %DynamicObject, ByRef used) As %DynamicObject [ Private ]
{
	set match = "", iterator = expected.%GetIterator()
	while iterator.%GetNext(.index, .row) {
		if line.line '= "" continue:row.line'=line.line
		if (line.part '= "") || (line.line = "") continue:row.part'=line.part
		if $data(used(index)) { set:match="" match = row continue }
		set match = row, used(index) = ""
		quit
	}
	quit match
}

ClassMethod Units(value As %String) As %Integer [ Private ]
{
	if '$isvalidnum(value) || (value < 0) || (value \ 1 '= +value) $$$ThrowStatus($$$ERROR($$$GeneralError, "Not a number of units: "_value))
	quit +value
}

/// What came in with a truck, in one line. "" while it is on the road.
ClassMethod Totals(uid As %String) As %DynamicObject
{
	set booking = ..%OpenId(uid)
	if '$isobject(booking) || (booking.receipt.Size = 0) quit ""
	set (received, short, rejected, over) = 0
	set iterator = ##class(%DynamicAbstractObject).%FromJSON(booking.receipt).lines.%GetIterator()
	while iterator.%GetNext(.index, .line) {
		set received = received + line.received, rejected = rejected + line.rejected, missing = line.shipped - line.received
		if missing > 0 { set short = short + missing } else { set over = over - missing }
	}
	quit {"number": (##class(SinceFriday.UBL.ReceiptAdvice).Number(uid)), "received": (received), "short": (short), "rejected": (rejected), "over": (over)}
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
