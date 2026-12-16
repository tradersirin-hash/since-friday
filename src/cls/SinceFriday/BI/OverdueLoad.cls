/// What the overdue trucks carry, and how many open orders wait for each part.
Class SinceFriday.BI.OverdueLoad [ ClassType = view, DependsOn = SinceFriday.BI.Functions, Not ProcedureBlock, SqlTableName = OverdueLoad, ViewQuery = {
SELECT l.uid AS lineId, t.uid AS truckId, l.productId AS partId, p.name AS part, l.quantityShipped AS units,
	COALESCE(s.ordersWaiting, 0) AS ordersWaiting
FROM SC_Data.SupplyShipment t
JOIN SC_Data.SupplyShipmentLine l ON l.supplyShipmentId = t.uid
LEFT JOIN SC_Data.Product p ON p.uid = l.productId
LEFT JOIN SinceFriday.ShortPart s ON s.productId = l.productId
WHERE t.actualTimeOfArrival IS NULL AND SinceFriday_BI.TruckState(t.estimatedTimeOfArrival, t.actualTimeOfArrival) = 'Overdue'
} ]
{

}
