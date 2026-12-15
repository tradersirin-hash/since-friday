/// What one undelivered truck would change if it stood at the dock now. Rebuilt by SinceFriday.Plan.
Class SinceFriday.TruckEffect Extends %Persistent [ Final ]
{

Property shipmentUid As %String(MAXLEN = 128) [ Required ];

/// Open orders that could be packed with this truck and cannot without it.
Property ordersReleased As %Integer;

/// Orders among them due within the planning horizon.
Property releasedDueSoon As %Integer;

/// Value of the released orders.
Property valueReleased As %Numeric(SCALE = 2);

Index uidIndex On shipmentUid [ IdKey, Unique ];

}
