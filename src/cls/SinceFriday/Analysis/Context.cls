/// Shared steps of the three issue analysis processes. It opens the analysis by the id in the
/// request and saves it itself: the issueId setter of SCO's context loses values set before it
/// (intersystems-community/sco-bug-reports, 6).
Class SinceFriday.Analysis.Context Extends SC.Core.BP.IssueContext
{

/// Facts about the truck, lot or damp spell, as JSON so the business process can store them.
Property facts As %String(MAXLEN = "");

/// The word the business process decides on.
Property situation As %String;

Method Load(request As SC.Core.BP.Message.IssueAnalysisRequest)
{
	set ..issue = ##class(SC.Core.Util.ScObjectUtil).getObjectByUid("Issue", request.issueId)
	set ..analysis = ##class(SC.Core.Data.Internal.IssueAnalysis).%OpenId(request.issueAnalysisId)
	if '$isobject(..issue) || '$isobject(..analysis) {
		$$$ThrowStatus($$$ERROR($$$GeneralError, "Issue "_request.issueId_" or its analysis is gone"))
	}
	set facts = ##class(SinceFriday.Facts).About(..issue.impactedObjectType, ..issue.impactedObjectId)
	set ..facts = facts.%ToJSON(), ..situation = facts.situation
	set ..analysis.processName = request.targetProcess
	set ..analysis.severity = ..issue.severity, ..analysis.urgency = 1
}

Method Facts() As %DynamicObject
{
	quit ##class(%DynamicAbstractObject).%FromJSON(..facts)
}

Method Explain(cause As %String, impact As %String)
{
	set ..analysis.rootCauseAnalysis = $extract(cause, 1, 512)
	set ..analysis.impactAnalysis = $extract(impact, 1, 512)
}

/// Add an option. The first recommended one becomes the recommendation of the analysis.
/// cost is in USD, time in hours.
Method Option(name As %String, description As %String, recommended As %Boolean = 0, cost As %Numeric = 0, time As %Numeric = 0)
{
	set option = ##class(SC.Core.Data.Internal.ActionScenario).%New()
	set option.optionNumber = ..analysis.scenarios.Count() + 1
	set option.optionName = $extract(name, 1, 64), option.description = $extract(description, 1, 512)
	set option.recommended = recommended, option.feasibility = 1
	set option.costImpact = cost, option.timeImpact = time
	do ..analysis.scenarios.Insert(option)
	if recommended, ..analysis.recommendation = "" set ..analysis.recommendation = $extract(name, 1, 128)
}

Method Finish()
{
	set ..analysis.status = ..analysis.#STATUSCOMPLETED
	$$$ThrowOnError(..analysis.%Save())
}

/// 1234.5 as "$1,234.50", or "$1,235" from a thousand up.
ClassMethod Money(value As %Numeric) As %String [ CodeMode = expression ]
{
"$"_$zstrip($fnumber(value, ",", $select(value < 1000: 2, 1: 0)), "<>W")
}

}
