/// A part that at least one open store order waits for. Rebuilt by SinceFriday.Plan.
Class SinceFriday.ShortPart Extends %Persistent [ Final ]
{

Property productId As %String(MAXLEN = 64) [ Required ];

/// Units that may still ship.
Property onShelf As %Numeric;

/// Units all open orders need.
Property needed As %Numeric;

Property ordersWaiting As %Integer;

/// Orders among them due within the planning horizon (setting horizonDays).
Property ordersDueSoon As %Integer;

Index productIndex On productId [ IdKey, Unique ];

}
