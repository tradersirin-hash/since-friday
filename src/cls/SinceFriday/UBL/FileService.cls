Include Ensemble

/// Business service: takes every DespatchAdvice that somebody puts into the folder ubl/in. A document
/// with mistakes goes to ubl/refused, next to a text file that says what is wrong.
Class SinceFriday.UBL.FileService Extends SinceFriday.UBL.Service
{

Parameter ADAPTER = "EnsLib.File.InboundAdapter";

Property Adapter As EnsLib.File.InboundAdapter;

/// A truck came in since the last refresh.
Property changed As %Boolean [ InitialExpression = 0, Private ];

Method OnProcessInput(pInput As %RegisteredObject, Output pOutput As %RegisteredObject) As %Status
{
	set name = ##class(%File).GetFilename(pInput.Attributes("Filename"))
	set status = ##super(pInput, .pOutput)
	if $$$ISERR(status) quit status
	if pOutput.code = 200 set:'pOutput.again ..changed = 1 quit $$$OK

	$$$LOGWARNING("Refused "_name_": "_pOutput.message)
	set folder = ##class(SinceFriday.UBL.Service).Folder("refused"), name = $zdatetime($horolog, 8)_"-"_name
	set name = $translate(name, " :")
	set refused = ##class(%Stream.FileBinary).%New()
	$$$QuitOnError(refused.LinkToFile(folder_name))
	$$$QuitOnError(refused.CopyFrom(pInput))
	$$$QuitOnError(refused.%Save())
	set reason = ##class(%Stream.FileCharacter).%New()
	set reason.TranslateTable = "UTF8"
	$$$QuitOnError(reason.LinkToFile(folder_name_".txt"))
	do reason.WriteLine(pOutput.message)
	quit reason.%Save()
}

/// One refresh serves any number of documents, so wait until the folder is empty.
Method OnTask() As %Status
{
	set status = ##super()
	if ..changed, ..%WaitForNextCallInterval || ..%QuitTask {
		set ..changed = 0, refreshed = ##class(SinceFriday.Shift).Refresh()
		if $$$ISERR(refreshed) $$$LOGSTATUS(refreshed)
	}
	quit status
}

}
