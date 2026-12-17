/// What became of a DespatchAdvice.
Class SinceFriday.UBL.Outcome Extends Ens.Response
{

/// Like an HTTP status: 200 the truck is in SCO, 400 the document has mistakes, 409 it does not fit to
/// what is here already, 413 it is too large.
Property code As %Integer;

/// Why it was refused.
Property message As %String(MAXLEN = 4000);

Property truckUid As %String(MAXLEN = 128);

/// Number the supplier gave the document.
Property documentId As %String(MAXLEN = 1000);

/// The same document came in before. Nothing changed.
Property again As %Boolean [ InitialExpression = 0 ];

/// Reasons to look twice, such as a lot that arrives too old for a store.
Property warnings As list Of %String(MAXLEN = 1000);

}
