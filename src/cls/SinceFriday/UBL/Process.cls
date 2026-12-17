/// Business process: one DespatchAdvice in, one truck in SCO. Every way in ends here, and it works on
/// one document at a time, so the same document from two sides cannot become two trucks.
Class SinceFriday.UBL.Process Extends Ens.BusinessProcess [ ClassType = persistent, ProcedureBlock ]
{

Method OnRequest(request As Ens.StreamContainer, Output response As SinceFriday.UBL.Outcome) As %Status
{
	set response = ##class(SinceFriday.UBL.Outcome).%New()
	quit ##class(SinceFriday.UBL.DespatchAdvice).Receive(request.Stream, response)
}

}
