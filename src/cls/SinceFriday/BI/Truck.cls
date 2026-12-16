/// Every truck from a supplier, with the state and the on-time answers of SinceFriday.Rules. The
/// on-time share of the KPIs is the number of "On time" divided by the number of delivered trucks.
Class SinceFriday.BI.Truck [ ClassType = view, DependsOn = SinceFriday.BI.Functions, Not ProcedureBlock, SqlTableName = Truck, ViewQuery = {
SELECT t.uid AS truckId, SUBSTRING(t.uid, 1, 8) AS truck, t.supplierId, s.name AS supplier,
	SinceFriday_BI.TruckState(estimatedTimeOfArrival, actualTimeOfArrival) AS state,
	CAST(estimatedTimeOfArrival AS DATE) AS due,
	CAST(requestedTimeOfArrival AS DATE) AS requested,
	CAST(committedTimeOfArrival AS DATE) AS promised,
	CAST(actualTimeOfArrival AS DATE) AS arrived,
	DATEDIFF('day', requestedTimeOfArrival, actualTimeOfArrival) AS daysLate,
	SinceFriday_BI.OnTime(actualTimeOfArrival, requestedTimeOfArrival) AS onRequest,
	SinceFriday_BI.OnTime(actualTimeOfArrival, committedTimeOfArrival) AS onPromise
FROM SC_Data.SupplyShipment t
LEFT JOIN SC_Data.Supplier s ON s.uid = t.supplierId
} ]
{

}
