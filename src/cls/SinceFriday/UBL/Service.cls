/// Business service without an adapter: the way from our own code into the production. The REST API
/// hands over a DespatchAdvice, the dock a truck that was booked in.
Class SinceFriday.UBL.Service Extends Ens.BusinessService
{

/// Business process that turns a DespatchAdvice into a truck.
Property TruckTarget As %String(MAXLEN = 128) [ InitialExpression = "Since Friday UBL Trucks" ];

/// Business operation that sends a ReceiptAdvice to the supplier.
Property ReceiptTarget As %String(MAXLEN = 128) [ InitialExpression = "Since Friday UBL Receipts" ];

Parameter SETTINGS = "TruckTarget:Basic:selector?context={Ens.ContextSearch/ProductionItems?targets=1&productionName=@productionId},ReceiptTarget:Basic:selector?context={Ens.ContextSearch/ProductionItems?targets=1&productionName=@productionId}";

Method OnProcessInput(pInput As %RegisteredObject, Output pOutput As %RegisteredObject) As %Status
{
	if pInput.%IsA("SinceFriday.UBL.ReceiptRequest") quit ..SendRequestAsync(..ReceiptTarget, pInput, "Receipt for truck "_$extract(pInput.truckUid, 1, 8))
	if pInput.Size > ##class(SinceFriday.UBL.Document).#MAXSIZE {
		// Do not even copy it: somebody may have put a video into the folder.
		set pOutput = ##class(SinceFriday.UBL.Outcome).%New(), pOutput.code = 413
		set pOutput.message = "A despatch advice can have up to 1 MB, and this has "_$justify(pInput.Size / 1000000, 0, 1)_" MB"
		quit $$$OK
	}
	// The message keeps its own copy. The file it came from may be gone when somebody looks at the trace.
	set copy = ##class(%Stream.GlobalBinary).%New()
	$$$QuitOnError(copy.CopyFrom(pInput))
	set status = ..SendRequestSync(..TruckTarget, ##class(Ens.StreamContainer).%New(copy), .pOutput, 60, "DespatchAdvice")
	// The message stays in the queue of the process, so the truck comes when the process runs again.
	if $$$ISOK(status), '$isobject($get(pOutput)) set status = $$$ERROR($$$GeneralError, "The production did not answer in time")
	quit status
}

/// in: despatch advices to read. refused: those with mistakes. out: receipt advices.
ClassMethod Folder(name As %String) As %String
{
	quit ##class(SinceFriday.Setup).Folder("ubl")_name_"/"
}

/// Hand over a DespatchAdvice and wait for the outcome. Run SinceFriday.Shift.Refresh afterwards.
ClassMethod Announce(stream As %Stream.Object, Output outcome As SinceFriday.UBL.Outcome) As %Status
{
	set status = ##class(Ens.Director).CreateBusinessService("Since Friday UBL API", .service)
	if $$$ISERR(status) quit status
	quit service.ProcessInput(stream, .outcome)
}

/// Send the ReceiptAdvice of a truck on its way. The supplier of a truck without a DespatchAdvice does
/// not expect one; the API gives it out when asked.
ClassMethod SendReceipt(uid As %String) As %Status
{
	if '##class(SinceFriday.UBL.DespatchAdvice).%ExistsId(uid) quit $$$OK
	set status = ##class(Ens.Director).CreateBusinessService("Since Friday UBL API", .service)
	if $$$ISERR(status) quit status
	set request = ##class(SinceFriday.UBL.ReceiptRequest).%New(), request.truckUid = uid
	quit service.ProcessInput(request)
}

}
