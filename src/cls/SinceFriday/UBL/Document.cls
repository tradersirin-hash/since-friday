Include %occSAX

/// Reads and checks any UBL 2.1 document. Nothing in here knows about trucks or warehouses.
///
/// The parser is IRIS's own SAX parser with the official OASIS schemas. %XML.XPATH.Document would be
/// shorter, but it ignores the flags for validation and against DTDs, and then reads any file of this
/// server into the document through an external entity.
Class SinceFriday.UBL.Document [ Abstract, Final ]
{

/// All UBL 2 document types live in this namespace plus their name and "-2".
Parameter UBL = "urn:oasis:names:specification:ubl:schema:xsd:";

/// Aggregates: elements that hold other elements.
Parameter CAC = "urn:oasis:names:specification:ubl:schema:xsd:CommonAggregateComponents-2";

/// Basics: elements that hold a value.
Parameter CBC = "urn:oasis:names:specification:ubl:schema:xsd:CommonBasicComponents-2";

/// Bytes. A despatch advice of this size has more than a thousand lines.
Parameter MAXSIZE = 1000000;

/// UBL itself allows a party inside a party inside a party, without end.
Parameter MAXDEPTH = 40;

Parameter NODTD = "The document has a DTD. UBL documents have none, and a DTD could read files of this server";

/// Check a document against the schema of its type and read it. tree is one object per element:
/// {"text": "480", "unitCode": "EA"} for a value, {"cbc:ID": [...], "cac:Item": [...]} for an
/// aggregate. Use Text and All to find your way in it.
ClassMethod Read(stream As %Stream.Object, type As %String, Output tree As %DynamicObject) As %Status
{
	set tree = {}, status = $$$OK
	try {
		if stream.Size > ..#MAXSIZE $$$ThrowStatus($$$ERROR($$$GeneralError, "The document is larger than 1 MB"))
		do stream.Rewind()
		// The parser refuses what a DTD contains. This also catches one that is empty.
		if $translate(stream.Read(4000), $char(0)) [ "<!DOCTYPE" $$$ThrowStatus($$$ERROR($$$GeneralError, ..#NODTD))
		do stream.Rewind()
		set flags = $$$SAXVALIDATION + $$$SAXNAMESPACES + $$$SAXNAMESPACEPREFIXES + $$$SAXVALIDATIONSCHEMA + $$$SAXVALIDATIONPROHIBITDTDS
		set schemas = ##class(SinceFriday.UBL.Schemas).%New()
		set parsed = ##class(%XML.TextReader).ParseStream(stream, .reader, schemas, flags, , ##class(SinceFriday.UBL.Schemas).Location(type))
		if schemas.refused '= "" $$$ThrowStatus($$$ERROR($$$GeneralError, "The document asks for a schema that is not part of UBL 2.1: "_schemas.refused))
		if $$$ISERR(parsed) $$$ThrowStatus($$$ERROR($$$GeneralError, ..Plain($system.Status.GetErrorText(parsed))))

		set depth = 0, node(0) = {}, root = "", errors = []
		while reader.Read() {
			set kind = reader.NodeType
			if (kind = "error") || (kind = "warning") || (kind = "fatalerror") {
				do errors.%Push(reader.Value)
			} elseif kind = "element" {
				if root = "" {
					set root = reader.LocalName, found = reader.NamespaceUri
					if (root '= type) || (found '= (..#UBL_type_"-2")) $$$ThrowStatus($$$ERROR($$$GeneralError, "This is not a UBL 2 "_type_". It starts with "_root_" from "_$select(found = "": "no namespace", 1: found)))
				}
				set depth = depth + 1
				if depth > ..#MAXDEPTH $$$ThrowStatus($$$ERROR($$$GeneralError, "The elements are nested too deep"))
				set node(depth) = {}, uri = reader.NamespaceUri
				set name = $case(uri, ..#CBC: "cbc:", ..#CAC: "cac:", : "other:")_reader.LocalName
				if reader.MoveToAttributeName("unitCode") { set node(depth).unitCode = reader.Value do reader.MoveToElement() }
				if 'node(depth - 1).%IsDefined(name) do node(depth - 1).%Set(name, [])
				do node(depth - 1).%Get(name).%Push(node(depth))
			} elseif kind = "chars" {
				set node(depth).text = node(depth).text_reader.Value
			} elseif kind = "endelement" {
				kill node(depth)
				set depth = depth - 1
			}
		}
		if errors.%Size() $$$ThrowStatus($$$ERROR($$$GeneralError, "Not valid against the UBL 2.1 schema: "_..Plain(errors.%Get(0))_$select(errors.%Size() > 1: " (and "_(errors.%Size() - 1)_" more)", 1: "")))
		set tree = node(0).%GetIterator()
		do tree.%GetNext(.name, .documents)
		set tree = documents.%Get(0)
		set version = ..Text(tree, "cbc:UBLVersionID")
		if version '= "", $piece(version, ".") '= 2 $$$ThrowStatus($$$ERROR($$$GeneralError, "This is UBL "_version_", only UBL 2 can be read"))
	} catch error {
		set status = error.AsStatus()
	}
	quit status
}

/// The message of the parser without its own address.
ClassMethod Plain(message As %String) As %String [ Private ]
{
	set message = $replace($replace(message, "ERROR #6301: SAX XML Parser Error: ", ""), " while processing Anonymous Stream", "")
	if message [ "DTD's explicity prohibited" quit ..#NODTD
	quit $extract($replace(message, "'"_..#CBC_"'", "cbc"), 1, 600)
}

/// All elements at a path below a node, such as "cac:Item/cac:ItemInstance".
ClassMethod All(node As %DynamicObject, path As %String) As %DynamicArray
{
	set found = [].%Push(node)
	for i = 1:1:$length(path, "/") {
		set step = $piece(path, "/", i), next = [], iterator = found.%GetIterator()
		while iterator.%GetNext(.index, .parent) {
			continue:'parent.%IsDefined(step)
			set children = parent.%Get(step).%GetIterator()
			while children.%GetNext(.number, .child) { do next.%Push(child) }
		}
		set found = next
	}
	quit found
}

/// The value at the first of these paths that has one. Separate paths with a comma.
ClassMethod Text(node As %DynamicObject, paths As %String) As %String
{
	set value = ""
	for i = 1:1:$length(paths, ",") {
		set iterator = ..All(node, $piece(paths, ",", i)).%GetIterator()
		while iterator.%GetNext(.index, .found) { set value = $zstrip(found.text, "<>WC") quit:value'="" }
		quit:value'=""
	}
	quit value
}

}
