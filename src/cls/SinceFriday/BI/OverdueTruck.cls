/// The trucks that were due before the business date and have no receipt. The urgency puts them in the
/// order to ask for them: first the trucks that release orders due within a week, as on the page, then
/// the trucks with another part that orders wait for, then the rest. Within each group the truck that
/// was last seen nearest comes first. The part is the one that orders wait for, or else the largest.
Class SinceFriday.BI.OverdueTruck [ ClassType = view, DependsOn = SinceFriday.BI.Functions, Not ProcedureBlock, SqlTableName = OverdueTruck, ViewQuery = {
SELECT t.uid AS truckId, f.part, f.units, COALESCE(s.ordersWaiting, 0) AS ordersWaiting, f.carrier, f.daysOverdue, f.kmLeft, f.askFirst,
	f.ordersReleased, f.releasedDueSoon, f.valueReleased,
	CASE WHEN CAST(t.estimatedTimeOfArrival AS DATE) > SinceFriday_BI.PreviousWorkday() THEN 1 ELSE 0 END AS dueWhileAway,
	CASE WHEN f.releasedDueSoon > 0 THEN 2000000 WHEN f.ordersReleased > 0 THEN 1000000 ELSE 0 END
		+ f.releasedDueSoon * 10 - COALESCE(f.kmLeft / 10, 100) AS urgency
FROM SC_Data.SupplyShipment t,
	JSON_TABLE(SinceFriday_BI.Truck(t.uid), '$' COLUMNS(
		partId VARCHAR(64) PATH '$.load[0].part',
		part VARCHAR(128) PATH '$.load[0].name',
		units INTEGER PATH '$.load[0].quantity',
		carrier VARCHAR(64) PATH '$.carrier',
		daysOverdue INTEGER PATH '$.daysOverdue',
		kmLeft INTEGER PATH '$.kmLeft',
		askFirst VARCHAR(128) PATH '$.askFirst',
		ordersReleased INTEGER PATH '$.ordersReleased',
		releasedDueSoon INTEGER PATH '$.releasedDueSoon',
		valueReleased NUMERIC(15,2) PATH '$.valueReleased')) f
	LEFT JOIN SinceFriday.ShortPart s ON s.productId = f.partId
WHERE t.actualTimeOfArrival IS NULL AND SinceFriday_BI.TruckState(t.estimatedTimeOfArrival, t.actualTimeOfArrival) = 'Overdue'
} ]
{

}
