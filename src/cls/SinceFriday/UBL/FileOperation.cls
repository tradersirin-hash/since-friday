/// Business operation: writes the ReceiptAdvice of a truck into the folder ubl/out. To send it by HTTP,
/// SFTP or AS2 instead, change the adapter; the document stays the same.
Class SinceFriday.UBL.FileOperation Extends Ens.BusinessOperation
{

Parameter ADAPTER = "EnsLib.File.OutboundAdapter";

Property Adapter As EnsLib.File.OutboundAdapter;

Parameter INVOCATION = "Queue";

Method Send(request As SinceFriday.UBL.ReceiptRequest, Output response As Ens.Response) As %Status
{
	set status = ##class(SinceFriday.UBL.ReceiptAdvice).Write(request.truckUid, .document, .number)
	if $$$ISERR(status) quit status
	quit ..Adapter.PutStream(number_".xml", document)
}

XData MessageMap
{
<MapItems>
  <MapItem MessageType="SinceFriday.UBL.ReceiptRequest"><Method>Send</Method></MapItem>
</MapItems>
}

}
