/// Store orders that wait for a part which is on an overdue truck: one row for every order, part and
/// truck. Several trucks may carry the part, so count orders, not rows.
Class SinceFriday.BI.StuckOrder [ ClassType = view, DependsOn = SinceFriday.BI.OverdueLoad, Not ProcedureBlock, SqlTableName = StuckOrder, ViewQuery = {
SELECT DISTINCT %EXACT(l.truckId) AS truckId, %EXACT(o.uid) AS orderId, %EXACT(SUBSTRING(o.uid, 1, 8)) AS storeOrder, %EXACT(c.name) AS store,
	w.committedShipDate AS shipBy, SinceFriday_BI.OrderState(o.orderStatus, o.committedShipDate) AS state, %EXACT(l.part) AS part, l.units, m.missing, w.openValue
FROM SinceFriday.OrderPlan w
JOIN SC_Data.SalesOrder o ON o.uid = w.orderUid
LEFT JOIN SC_Data.Customer c ON c.uid = o.customerId,
	JSON_TABLE(w.detail, '$[*]' COLUMNS(partId VARCHAR(64) PATH '$.part', missing INTEGER PATH '$.missing')) m,
	SinceFriday_BI.OverdueLoad l
WHERE w.state = 'Waiting' AND l.partId = m.partId
} ]
{

}
