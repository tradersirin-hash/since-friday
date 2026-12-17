/// Writes the UBL 2.1 ReceiptAdvice of a truck that was booked in: what came, what is short and what
/// goes back, with the lots and their dates. It works for every truck; one that was announced with a
/// DespatchAdvice also gets the references to it.
Class SinceFriday.UBL.ReceiptAdvice [ Abstract, Final ]
{

/// Number of the document. One truck is booked in once, so it has one receipt. A UUID is shortened like
/// everywhere on the page.
ClassMethod Number(uid As %String) As %String
{
	quit "RA-"_$zconvert($select($length(uid) = 36: $extract(uid, 1, 8), 1: uid), "U")
}

/// Write the document and check it against the official schema before anybody gets it.
ClassMethod Write(uid As %String, Output document As %Stream.GlobalBinary, Output number As %String) As %Status
{
	set status = $$$OK, number = ..Number(uid), document = ##class(%Stream.GlobalBinary).%New()
	try {
		set booking = ##class(SinceFriday.Dock).%OpenId(uid)
		if '$isobject(booking) $$$ThrowStatus($$$ERROR($$$GeneralError, "Truck "_$extract(uid, 1, 8)_" is not booked in, so there is no receipt"))
		if booking.receipt.Size = 0 $$$ThrowStatus($$$ERROR($$$GeneralError, "Truck "_$extract(uid, 1, 8)_" was booked in by version 1.0.0, which kept no receipt"))
		set receipt = ##class(%DynamicAbstractObject).%FromJSON(booking.receipt)
		set truck = ##class(SC.Core.Util.ScObjectUtil).getObjectByUid("SupplyShipment", uid)
		set advice = ##class(SinceFriday.UBL.DespatchAdvice).ContentOf(uid)

		set writer = ##class(%XML.Writer).%New(), writer.Charset = "UTF-8", writer.Indent = 1
		// The usual look of UBL: the document type without a prefix, its parts with cac and cbc.
		set root = ##class(SinceFriday.UBL.Document).#UBL_"ReceiptAdvice-2", writer.DefaultXmlns = root
		$$$ThrowOnError(writer.OutputToStream(.document))
		$$$ThrowOnError(writer.StartDocument())
		$$$ThrowOnError(writer.AddNamespace(##class(SinceFriday.UBL.Document).#CAC, "cac"))
		$$$ThrowOnError(writer.AddNamespace(##class(SinceFriday.UBL.Document).#CBC, "cbc"))
		$$$ThrowOnError(writer.RootElement("ReceiptAdvice", root))
		do ..Put(writer, "cbc:UBLVersionID", "2.1")
		do ..Put(writer, "cbc:ID", number)
		do ..Put(writer, "cbc:IssueDate", $zdate(booking.bookedOn, 3))
		do ..Put(writer, "cbc:LineCountNumeric", receipt.lines.%Size())
		if $isobject(advice) do ..Put(writer, "cac:DespatchDocumentReference/cbc:ID", advice.document)
		do ..Open(writer, "cac:DeliveryCustomerParty/cac:Party"), ..Party(writer, "Location", truck.destinationLocationId), ..Close(writer, 2)
		do ..Open(writer, "cac:DespatchSupplierParty"), ..Put(writer, "cbc:CustomerAssignedAccountID", truck.supplierId)
		do ..Open(writer, "cac:Party"), ..Party(writer, "Supplier", truck.supplierId), ..Close(writer, 2)
		do ..Open(writer, "cac:Shipment")
		do ..Put(writer, "cbc:ID", $select($isobject(advice) && (advice.shipment '= ""): advice.shipment, 1: uid))
		do ..Open(writer, "cac:Delivery")
		do ..Put(writer, "cbc:ActualDeliveryDate", $extract(truck.actualTimeOfArrival, 1, 10)), ..Put(writer, "cbc:ActualDeliveryTime", $extract(truck.actualTimeOfArrival, 12, 19))
		do ..Close(writer, 2)
		set iterator = receipt.lines.%GetIterator()
		while iterator.%GetNext(.index, .line) { do ..Line(writer, index + 1, line) }
		$$$ThrowOnError(writer.EndRootElement())
		$$$ThrowOnError(writer.EndDocument())
		$$$ThrowOnError(document.%Save())
		do document.Rewind()
		$$$ThrowOnError(##class(SinceFriday.UBL.Document).Read(document, "ReceiptAdvice", .tree))
		do document.Rewind()
	} catch error {
		set status = error.AsStatus()
	}
	quit status
}

ClassMethod Line(writer As %XML.Writer, number As %Integer, line As %DynamicObject) [ Private ]
{
	set unit = $select(line.unit = "": "EA", 1: line.unit), missing = line.shipped - line.received
	do ..Open(writer, "cac:ReceiptLine")
	do ..Put(writer, "cbc:ID", number)
	do ..Put(writer, "cbc:ReceivedQuantity", +line.received, unit)
	if missing > 0 do ..Put(writer, "cbc:ShortQuantity", missing, unit)
	if line.rejected > 0 do ..Put(writer, "cbc:RejectedQuantity", +line.rejected, unit), ..Put(writer, "cbc:RejectReason", line.reason)
	if missing < 0 do ..Put(writer, "cbc:OversupplyQuantity", -missing, unit)
	if line.orderLine '= "" {
		do ..Open(writer, "cac:OrderLineReference"), ..Put(writer, "cbc:LineID", line.orderLine)
		if line.order '= "" do ..Put(writer, "cac:OrderReference/cbc:ID", line.order)
		do ..Close(writer, 1)
	}
	if line.despatchLine '= "" do ..Put(writer, "cac:DespatchLineReference/cbc:LineID", line.despatchLine)
	do ..Open(writer, "cac:Item")
	do ..Put(writer, "cbc:Name", ##class(SinceFriday.Rules).ProductName(line.part))
	do ..Put(writer, "cac:BuyersItemIdentification/cbc:ID", line.part)
	set iterator = line.lots.%GetIterator()
	while iterator.%GetNext(.index, .lot) {
		continue:(lot.lotNumber="")&&(lot.expires="")
		do ..Open(writer, "cac:ItemInstance/cac:LotIdentification")
		do ..Put(writer, "cbc:LotNumberID", lot.lotNumber), ..Put(writer, "cbc:ExpiryDate", lot.expires)
		do ..Close(writer, 2)
	}
	do ..Close(writer, 2)
}

ClassMethod Party(writer As %XML.Writer, type As %String, uid As %String) [ Private ]
{
	do ..Put(writer, "cac:PartyIdentification/cbc:ID", uid)
	do ..Put(writer, "cac:PartyName/cbc:Name", ##class(SC.Core.Util.ScObjectUtil).getObjectByUid(type, uid).name)
}

/// Write a value, with the aggregates around it. An empty value writes nothing: the schema allows no
/// empty quantity, date or number.
ClassMethod Put(writer As %XML.Writer, path As %String, value As %String, unit As %String = "") [ Private ]
{
	// A note typed on the page can hold characters that XML does not allow.
	set value = $zstrip($zstrip(value, "*C"), "<>W") quit:value=""
	do ..Open(writer, path)
	if unit '= "" $$$ThrowOnError(writer.WriteAttribute("unitCode", unit))
	$$$ThrowOnError(writer.WriteChars(value))
	do ..Close(writer, $length(path, "/"))
}

ClassMethod Open(writer As %XML.Writer, path As %String) [ Private ]
{
	for i = 1:1:$length(path, "/") {
		set step = $piece(path, "/", i)
		$$$ThrowOnError(writer.Element($piece(step, ":", 2), $select($piece(step, ":") = "cbc": ##class(SinceFriday.UBL.Document).#CBC, 1: ##class(SinceFriday.UBL.Document).#CAC)))
	}
}

ClassMethod Close(writer As %XML.Writer, levels As %Integer) [ Private ]
{
	for i = 1:1:levels { $$$ThrowOnError(writer.EndElement()) }
}

}
