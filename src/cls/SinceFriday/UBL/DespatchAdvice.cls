/// Trucks that suppliers announced with a UBL 2.1 DespatchAdvice. Receive turns the document into a
/// shipment with its lines in SCO, so the truck is expected like every other one. The goods come in
/// later through SinceFriday.Dock, also like every other truck.
Class SinceFriday.UBL.DespatchAdvice Extends %Persistent [ Final ]
{

/// The shipment this document created.
Property truckUid As %String(MAXLEN = 128) [ Required ];

/// Number the supplier gave the document.
Property documentId As %String(MAXLEN = 128);

Property supplierId As %String(MAXLEN = 128);

/// Business date on which it came in.
Property receivedOn As %Date [ InitialExpression = {##class(SinceFriday.Clock).Today()} ];

/// UTC
Property receivedAt As %TimeStamp [ InitialExpression = {$zdatetime($ztimestamp, 3)} ];

/// JSON: what Content read from the document.
Property content As %Stream.GlobalCharacter;

/// The document as it came in.
Property document As %Stream.GlobalBinary;

Index truckIndex On truckUid [ IdKey, Unique ];

/// UN/ECE Recommendation 20 codes that mean one piece: each, one, piece. The warehouse counts packs.
Parameter UNITS = "EA,C62,H87";

/// More than this on one line is a typing mistake, not a truck.
Parameter MOSTUNITS = 999999;

// ---------------------------------------------------------------- receiving

/// Check a document and create its truck. A document with a mistake creates nothing: half a truck in
/// SCO is worse than none. The same document again changes nothing.
ClassMethod Receive(stream As %Stream.Object, outcome As SinceFriday.UBL.Outcome) As %Status
{
	set outcome.code = 400
	set status = ##class(SinceFriday.UBL.Document).Read(stream, "DespatchAdvice", .tree)
	if $$$ISERR(status) set outcome.message = $replace($system.Status.GetErrorText(status), "ERROR #5001: ", "") quit $$$OK
	set content = ..Content(tree, .problems)
	set outcome.documentId = content.document
	if problems.%Size() set outcome.message = ..Sentences(problems) quit $$$OK

	set uid = ..TruckUid(content.supplier, content.document), outcome.truckUid = uid
	set known = ..%OpenId(uid)
	if $isobject(known) {
		if known.content.Read(3000000) = content.%ToJSON() set outcome.code = 200, outcome.again = 1 quit $$$OK
		set outcome.code = 409, outcome.message = "Despatch advice "_content.document_" of "_##class(SinceFriday.Rules).SupplierName(content.supplier)_" came in before with other content. A correction needs a new number"
		quit $$$OK
	}
	// A truck that SCO knows from somewhere else must not be there twice.
	if content.shipment '= "", $isobject(##class(SC.Core.Util.ScObjectUtil).getObjectByUid("SupplyShipment", content.shipment)) {
		set outcome.code = 409, outcome.message = "Shipment "_content.shipment_" is in SCO already"
		quit $$$OK
	}
	set status = ..Save(uid, content, stream)
	if $$$ISERR(status) quit status
	set outcome.code = 200
	set iterator = ..Warnings(content).%GetIterator()
	while iterator.%GetNext(.index, .warning) { do outcome.warnings.Insert(warning) }
	quit $$$OK
}

/// The same supplier and document number always give the same id (a name-based UUID, RFC 9562), so a
/// document that comes twice cannot create two trucks.
ClassMethod TruckUid(supplier As %String, document As %String) As %String [ Private ]
{
	set hash = $system.Encryption.SHA1Hash($zconvert("DespatchAdvice|"_supplier_"|"_document, "O", "UTF8")), hex = ""
	for i = 1:1:16 {
		set byte = $ascii(hash, i)
		if i = 7 set byte = byte # 16 + 80
		if i = 9 set byte = byte # 64 + 128
		set hex = hex_$extract("0"_$zhex(byte), *-1, *)
	}
	set hex = $zconvert(hex, "L")
	quit $extract(hex, 1, 8)_"-"_$extract(hex, 9, 12)_"-"_$extract(hex, 13, 16)_"-"_$extract(hex, 17, 20)_"-"_$extract(hex, 21, 32)
}

ClassMethod Save(uid As %String, content As %DynamicObject, stream As %Stream.Object) As %Status [ Private ]
{
	set status = $$$OK
	tstart
	try {
		set truck = ##class(SC.Data.SupplyShipment).%New()
		set truck.uid = uid, truck.externalShipmentID = content.document, truck.orderCreatedSource = "UBL DespatchAdvice"
		set truck.supplierId = content.supplier, truck.originLocationId = content.supplier
		set truck.destinationLocationId = ##class(SinceFriday.Config).Get("location")
		set truck.carrierId = content.carrier, truck.status = "Shipped", truck.actualShipDate = content.shipped
		set truck.estimatedTimeOfArrival = content.due, truck.committedTimeOfArrival = content.promised, truck.requestedTimeOfArrival = content.requested
		$$$ThrowOnError(truck.%Save())
		set iterator = content.lines.%GetIterator()
		while iterator.%GetNext(.index, .line) {
			set row = ##class(SC.Data.SupplyShipmentLine).%New()
			set row.uid = uid_"-"_line.line, row.supplyShipmentId = uid, row.lineNumber = line.line
			set row.productId = line.part, row.quantityShipped = line.quantity, row.unitOfMeasure = "Each"
			set order = line.order, number = line.orderLine, part = line.part
			&sql(SELECT uid INTO :orderLine FROM SC_Data.PurchaseOrderLine WHERE purchaseOrderId = :order AND lineNumber = :number AND productId = :part)
			if SQLCODE = 0 set row.purchaseOrderId = order, row.purchaseOrderLineNumber = number, row.purchaseOrderLineId = orderLine
			$$$ThrowOnError(row.%Save())
		}
		set advice = ..%New()
		set advice.truckUid = uid, advice.documentId = content.document, advice.supplierId = content.supplier
		do content.%ToJSON(advice.content)
		do stream.Rewind()
		$$$ThrowOnError(advice.document.CopyFrom(stream))
		$$$ThrowOnError(advice.%Save())
		tcommit
	} catch error {
		trollback
		set status = error.AsStatus()
	}
	quit status
}

// ---------------------------------------------------------------- reading

/// What the warehouse needs from a DespatchAdvice, in SCO's own ids. problems lists everything that is
/// wrong, so the supplier can repair it in one go.
ClassMethod Content(advice As %DynamicObject, Output problems As %DynamicArray) As %DynamicObject
{
	set problems = []
	set content = {"document": (..Text(advice, "cbc:ID"))}
	if (content.document = "") || ($length(content.document) > 128) do problems.%Push("The document needs a number of up to 128 characters")

	set supplier = "cac:DespatchSupplierParty/"
	set names = ..Values(advice, supplier_"cbc:CustomerAssignedAccountID,"_supplier_"cac:Party/cac:PartyIdentification/cbc:ID,"_supplier_"cac:Party/cac:PartyName/cbc:Name")
	set content.supplier = ..FindSupplier(names)
	if content.supplier = "" do problems.%Push("SCO does not know the supplier "_$select(names = "": "(no id and no name)", 1: $listtostring(names, ", ")))

	// Is it for us? A document without any id of the place is taken at its word.
	set place = ..Values(advice, "cac:Shipment/cac:Delivery/cac:DeliveryLocation/cbc:ID")
	if place = "" set place = ..Values(advice, "cac:DeliveryCustomerParty/cac:Party/cac:PartyIdentification/cbc:ID")
	set here = ##class(SC.Core.Util.ScObjectUtil).getObjectByUid("Location", ##class(SinceFriday.Config).Get("location"))
	if place '= "", '$listfind(place, here.uid), (here.gln = "") || '$listfind(place, here.gln) do problems.%Push("The delivery goes to "_$listtostring(place, ", ")_", and this is "_here.uid)

	set content.shipment = ..Text(advice, "cac:Shipment/cbc:ID")
	set delivery = "cac:Shipment/cac:Delivery/", stage = "cac:Shipment/cac:ShipmentStage/"
	set content.promised = ..Moment(advice, delivery_"cac:PromisedDeliveryPeriod/cbc:End,"_delivery_"cac:PromisedDeliveryPeriod/cbc:Start")
	set content.due = ..Moment(advice, delivery_"cac:EstimatedDeliveryPeriod/cbc:End,"_delivery_"cac:EstimatedDeliveryPeriod/cbc:Start,"_stage_"cbc:EstimatedDelivery")
	if content.due = "" set content.due = content.promised
	if content.due = "" do problems.%Push("It does not say when the truck arrives (Shipment/Delivery/EstimatedDeliveryPeriod/EndDate)")
	set content.requested = ..Moment(advice, delivery_"cac:RequestedDeliveryPeriod/cbc:End,"_delivery_"cac:RequestedDeliveryPeriod/cbc:Start,"_stage_"cbc:RequiredDelivery")
	set content.shipped = ..Moment(advice, delivery_"cac:Despatch/cbc:ActualDespatch,cbc:Issue")
	set content.carrier = ..FindCarrier(..Values(advice, stage_"cac:CarrierParty/cac:PartyIdentification/cbc:ID,"_stage_"cac:CarrierParty/cac:PartyName/cbc:Name,"_delivery_"cac:CarrierParty/cac:PartyIdentification/cbc:ID,"_delivery_"cac:CarrierParty/cac:PartyName/cbc:Name"))

	set content.lines = [], iterator = ..All(advice, "cac:DespatchLine").%GetIterator()
	while iterator.%GetNext(.index, .source) {
		set line = ..Line(source, .wrong)
		set line.line = (index + 1) * 10
		if line.order = "" set line.order = ..Text(advice, "cac:OrderReference/cbc:ID")
		if $data(seen(line.despatchLine)) set wrong = wrong_$listbuild("its id is used twice")
		set seen(line.despatchLine) = ""
		if wrong '= "" do problems.%Push("Line "_line.despatchLine_": "_$listtostring(wrong, ", "))
		do content.lines.%Push(line)
	}
	// The day we asked for is the one the supplier is measured against. The order has it.
	if content.requested = "" {
		set order = content.lines.%Get(0).order, supplierId = content.supplier
		&sql(SELECT requestedDeliveryDate INTO :requested FROM SC_Data.PurchaseOrder WHERE uid = :order AND supplierId = :supplierId)
		if SQLCODE = 0 set content.requested = requested
	}
	quit content
}

/// One DespatchLine. wrong is a list of what does not fit.
ClassMethod Line(source As %DynamicObject, Output wrong As %List) As %DynamicObject [ Private ]
{
	set wrong = ""
	set line = {"line": "", "despatchLine": (..Text(source, "cbc:ID"))}
	// BuyersItemIdentification is our own number for the item.
	set item = ..Text(source, "cac:Item/cac:BuyersItemIdentification/cbc:ID"), gtin = ..Text(source, "cac:Item/cac:StandardItemIdentification/cbc:ID")
	set name = ..Text(source, "cac:Item/cbc:Name")
	set line.part = ##class(SinceFriday.Lots).FindItem($select(item '= "": item, 1: name))
	if line.part = "", gtin '= "" {
		&sql(SELECT TOP 1 uid INTO :part FROM SC_Data.Product WHERE gtin = :gtin)
		if SQLCODE = 0 set line.part = part
	}
	if line.part = "" set wrong = wrong_$listbuild("SCO does not know the item "_$select(item '= "": item, gtin '= "": gtin, name '= "": name, 1: "(no id and no name)"))

	set amount = ..All(source, "cbc:DeliveredQuantity").%Get(0)
	set quantity = $select($isobject(amount): $zstrip(amount.text, "<>WC"), 1: ""), line.unit = $select($isobject(amount): amount.unitCode, 1: "")
	if '$isvalidnum(quantity) || (quantity \ 1 '= +quantity) || (quantity < 1) || (quantity > ..#MOSTUNITS) set wrong = wrong_$listbuild("the quantity has to be a whole number from 1 to "_..#MOSTUNITS_", not "_$select(quantity = "": "empty", 1: quantity))
	do line.%Set("quantity", +quantity, "number")
	if '$listfind($listfromstring(..#UNITS), line.unit) set wrong = wrong_$listbuild($select(line.unit = "": "the quantity has no unit", 1: "unit "_line.unit_" is not a number of pieces")_" (use EA, C62 or H87)")

	// Several lots on one line come without a quantity for each. The earliest date is the safe one.
	set line.lotNumber = $extract(..Text(source, "cac:Item/cac:ItemInstance/cac:LotIdentification/cbc:LotNumberID"), 1, 128), line.expires = ""
	for path = "cac:Item/cac:ItemInstance/cac:LotIdentification/cbc:ExpiryDate", "cac:Item/cac:ItemInstance/cbc:BestBeforeDate" {
		set iterator = ..All(source, path).%GetIterator()
		while iterator.%GetNext(.index, .date) {
			set day = $extract($zstrip(date.text, "<>WC"), 1, 10)
			if $zdateh(day, 3, , , , , , , "") = "" set wrong = wrong_$listbuild("not an expiry date: "_day) continue
			if (line.expires = "") || (line.expires ] day) set line.expires = day
		}
	}
	set line.order = ..Text(source, "cac:OrderLineReference/cac:OrderReference/cbc:ID"), line.orderLine = ..Text(source, "cac:OrderLineReference/cbc:LineID")
	quit line
}

/// Nothing here stops the truck, but Sam should know before it arrives.
ClassMethod Warnings(content As %DynamicObject) As %DynamicArray
{
	set warnings = [], day = ##class(SinceFriday.Clock).Day(content.due), supplier = content.supplier
	set iterator = content.lines.%GetIterator()
	while iterator.%GetNext(.index, .line) {
		if '##class(SinceFriday.Rules).CanShip(line.expires, day) {
			set left = ##class(SinceFriday.Rules).DaysLeft(line.expires, day)
			do warnings.%Push(##class(SinceFriday.Facts).Count(line.quantity)_" x "_##class(SinceFriday.Rules).ProductName(line.part)_" expires on "_##class(SinceFriday.Facts).ShortDate(day + left)_", "_$select(left < 0: "before it arrives", 1: ##class(SinceFriday.Facts).Plural(left, "day")_" after it arrives")_": too late for a store")
		}
		set order = line.order
		if order '= "", '$data(asked(order)) {
			set asked(order) = ""
			&sql(SELECT COUNT(*) INTO :known FROM SC_Data.PurchaseOrder WHERE uid = :order AND supplierId = :supplier)
			if known = 0 do warnings.%Push("SCO has no purchase order "_order_" for this supplier")
		}
	}
	quit warnings
}

/// Date and time from the first pair of elements that has a date. "cbc:End" stands for cbc:EndDate and
/// cbc:EndTime. Only the day counts in this warehouse, so a missing time is midnight.
ClassMethod Moment(advice As %DynamicObject, stems As %String) As %String [ Private ]
{
	set moment = ""
	for i = 1:1:$length(stems, ",") {
		set stem = $piece(stems, ",", i)
		set date = $extract(..Text(advice, stem_"Date"), 1, 10)
		continue:$zdateh(date, 3, , , , , , , "")=""
		set time = $extract(..Text(advice, stem_"Time"), 1, 8)
		set moment = date_" "_$select($ztimeh(time, 1, "") = "": "00:00:00", 1: time)
		quit
	}
	quit moment
}

ClassMethod Text(node As %DynamicObject, paths As %String) As %String [ Private ]
{
	quit ##class(SinceFriday.UBL.Document).Text(node, paths)
}

ClassMethod All(node As %DynamicObject, path As %String) As %DynamicArray [ Private ]
{
	quit ##class(SinceFriday.UBL.Document).All(node, path)
}

/// Every value at these paths.
ClassMethod Values(advice As %DynamicObject, paths As %String) As %List [ Private ]
{
	set values = ""
	for i = 1:1:$length(paths, ",") {
		set iterator = ..All(advice, $piece(paths, ",", i)).%GetIterator()
		while iterator.%GetNext(.index, .found) {
			set value = $zstrip(found.text, "<>WC")
			if value '= "", '$listfind(values, value) set values = values_$listbuild(value)
		}
	}
	quit values
}

ClassMethod FindSupplier(names As %List) As %String [ Private ]
{
	set uid = ""
	for i = 1:1:$listlength(names) {
		set name = $list(names, i)
		&sql(SELECT TOP 1 uid INTO :uid FROM SC_Data.Supplier WHERE uid = :name OR sourceId = :name OR name = :name)
		quit:SQLCODE=0
		set uid = ""
	}
	quit uid
}

/// SCO's id, or the name as it was sent: an unknown carrier is no reason to refuse a truck.
ClassMethod FindCarrier(names As %List) As %String [ Private ]
{
	set uid = ""
	for i = 1:1:$listlength(names) {
		set name = $list(names, i)
		&sql(SELECT TOP 1 uid INTO :uid FROM SC_Data.Carrier WHERE uid = :name OR name = :name)
		quit:SQLCODE=0
		set uid = ""
	}
	quit $select(uid '= "": uid, names = "": "", 1: $extract($list(names, *), 1, 128))
}

/// The first ten problems in one text.
ClassMethod Sentences(problems As %DynamicArray) As %String [ Private ]
{
	set text = ""
	for i = 0:1:$select(problems.%Size() > 10: 9, 1: problems.%Size() - 1) { set text = text_$select(i: ". ", 1: "")_problems.%Get(i) }
	quit text_$select(problems.%Size() > 10: ". And "_(problems.%Size() - 10)_" more", 1: "")
}

// ---------------------------------------------------------------- for the page and the dock

/// What the document of this truck said, or "" for a truck that nobody announced.
ClassMethod ContentOf(uid As %String) As %DynamicObject
{
	set advice = ..%OpenId(uid)
	if '$isobject(advice) quit ""
	quit ##class(%DynamicAbstractObject).%FromJSON(advice.content)
}

/// Announced trucks that are still to come, the next one first, then those booked in today.
ClassMethod List() As %DynamicArray
{
	set today = ##class(SinceFriday.Clock).Today()
	&sql(DECLARE announced CURSOR FOR SELECT a.truckUid, a.documentId, s.estimatedTimeOfArrival, d.bookedOn INTO :uid, :document, :due, :booked
		FROM SinceFriday_UBL.DespatchAdvice a JOIN SC_Data.SupplyShipment s ON s.uid = a.truckUid LEFT JOIN SinceFriday.Dock d ON d.shipmentUid = a.truckUid
		WHERE d.bookedOn IS NULL OR d.bookedOn = :today)
	&sql(OPEN announced)
	for {
		&sql(FETCH announced)
		quit:SQLCODE
		set order(booked '= "", due, uid) = document
	}
	&sql(CLOSE announced)
	set result = [], here = "", due = "", uid = ""
	for {
		set here = $order(order(here)) quit:here=""
		for {
			set due = $order(order(here, due)) quit:due=""
			for {
				set uid = $order(order(here, due, uid), 1, document) quit:uid=""
				set facts = ##class(SinceFriday.Facts).Truck(uid), units = 0
				set iterator = facts.load.%GetIterator()
				while iterator.%GetNext(.index, .line) { set units = units + line.quantity }
				do result.%Push({"document": (document), "units": (+units), "facts": (facts), "warnings": (..Warnings(..ContentOf(uid))), "receipt": (##class(SinceFriday.Dock).Totals(uid))})
			}
		}
	}
	quit result
}

/// Forget the documents that came in after the given day, with their trucks. Take back the bookings first.
ClassMethod Undo(after As %Integer = 0)
{
	&sql(DELETE FROM SC_Data.SupplyShipmentLine WHERE supplyShipmentId IN (SELECT truckUid FROM SinceFriday_UBL.DespatchAdvice WHERE receivedOn > :after))
	if SQLCODE < 0 $$$ThrowStatus($$$ERROR($$$SQLError, SQLCODE, $get(%msg)))
	&sql(DELETE FROM SC_Data.SupplyShipment WHERE uid IN (SELECT truckUid FROM SinceFriday_UBL.DespatchAdvice WHERE receivedOn > :after))
	if SQLCODE < 0 $$$ThrowStatus($$$ERROR($$$SQLError, SQLCODE, $get(%msg)))
	&sql(DELETE FROM SinceFriday_UBL.DespatchAdvice WHERE receivedOn > :after)
	if SQLCODE < 0 $$$ThrowStatus($$$ERROR($$$SQLError, SQLCODE, $get(%msg)))
}

}
