/// Gives the parser the official UBL 2.1 schemas from our own folder, whatever address it asks for.
/// A document can name any file or web address in xsi:schemaLocation. Without this class the parser
/// goes there, so a stranger's document could make this server call other machines.
Class SinceFriday.UBL.Schemas Extends %XML.SAX.EntityResolver [ Final ]
{

/// The first address a document asked for that is not a UBL schema.
Property refused As %String(MAXLEN = "");

Method resolveEntity(publicID As %Library.String, systemID As %Library.String) As %Library.Integer
{
	set name = $piece($translate(systemID, "\", "/"), "/", *), file = ""
	for folder = "maindoc/", "common/" { if name ?1.ANP1"-2.1.xsd", ##class(%File).Exists(..Folder()_folder_name) set file = ..Folder()_folder_name }
	if file = "" {
		// An empty answer ends the reading. No answer would let the parser open the address itself.
		if ..refused = "" set ..refused = systemID
		quit ##class(%XML.SAX.StreamAdapter).%New(##class(%Library.GlobalBinaryStream).%New())
	}
	set stream = ##class(%Library.FileBinaryStream).%New()
	set stream.Filename = file
	quit ##class(%XML.SAX.StreamAdapter).%New(stream)
}

ClassMethod Folder() As %String
{
	quit ##class(SinceFriday.Setup).Folder("ubl")_"xsd/"
}

/// What the parser wants to know: namespace, blank, schema file.
ClassMethod Location(type As %String) As %String
{
	quit ##class(SinceFriday.UBL.Document).#UBL_type_"-2 "_..Folder()_"maindoc/UBL-"_type_"-2.1.xsd"
}

}
