/// A storage zone of the warehouse. Our own data, see data/README.md.
Class SinceFriday.Zone Extends %Persistent [ Final ]
{

Property code As %String(MAXLEN = 16) [ Required ];

Property name As %String(MAXLEN = 64);

/// Does the air from the dock doors reach the stock here?
Property outsideAir As %Boolean;

Property note As %String(MAXLEN = 256);

Index codeIndex On code [ IdKey, Unique ];

}
