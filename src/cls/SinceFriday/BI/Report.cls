/// Everything the Power BI report shows, in one query: every truck, and an overdue truck once more for
/// each store order that waits for a part on it. One query on purpose: the Community Edition takes
/// eight connections at a time, and Power BI opens at least two for every query and keeps them a while.
/// Read it whole: a condition on the truck would also reach into the numbering of the call order.
Class SinceFriday.BI.Report [ ClassType = view, DependsOn = (SinceFriday.BI.Truck, SinceFriday.BI.OverdueTruck, SinceFriday.BI.StuckOrder), Not ProcedureBlock, SqlTableName = Report, ViewQuery = {
SELECT SinceFriday_BI.Today() AS businessDate, t.truckId, t.truck, t.supplierId, t.supplier, t.state, t.due, t.requested, t.promised, t.arrived,
	t.daysLate, t.onRequest, t.onPromise,
	o.part, o.units, o.ordersWaiting, o.carrier, o.daysOverdue, o.kmLeft, o.askFirst, o.ordersReleased, o.releasedDueSoon, o.valueReleased,
	o.dueWhileAway,
	CASE WHEN o.truckId IS NOT NULL THEN DENSE_RANK() OVER (ORDER BY o.urgency DESC, t.truckId) END AS callOrder,
	s.orderId, s.storeOrder, s.store, s.shipBy, s.state AS orderState, s.part AS waitsFor, s.units AS unitsOnTruck, s.missing, s.openValue
FROM SinceFriday_BI.Truck t
LEFT JOIN SinceFriday_BI.OverdueTruck o ON o.truckId = t.truckId
LEFT JOIN SinceFriday_BI.StuckOrder s ON s.truckId = t.truckId
} ]
{

}
