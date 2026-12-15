/// The packing plan for one open store order on the current business date. Rebuilt by SinceFriday.Plan.
Class SinceFriday.OrderPlan Extends %Persistent [ Final ]
{

Property orderUid As %String(MAXLEN = 128) [ Required ];

/// Ready: every part is on the shelf. Waiting: at least one part is not.
Property state As %String(VALUELIST = ",Ready,Waiting");

/// The part with the largest gap.
Property waitsFor As %String(MAXLEN = 64);

Property committedShipDate As %Date;

/// Value of what is still to be packed.
Property openValue As %Numeric(SCALE = 2);

/// JSON: [{"part","lot","quantity"}] when ready, [{"part","missing"}] when waiting.
Property detail As %String(MAXLEN = 8000);

Index uidIndex On orderUid [ IdKey, Unique ];

Index stateIndex On state;

}
