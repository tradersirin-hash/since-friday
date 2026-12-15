/// How much damp a part tolerates. Our own data, see data/README.md.
Class SinceFriday.Care Extends %Persistent [ Final ]
{

Property productId As %String(MAXLEN = 64) [ Required ];

/// Highest relative humidity (%) the part tolerates for a day or more.
Property maxHumidity As %Numeric(SCALE = 1);

/// What happens above it.
Property effect As %String(MAXLEN = 256);

Index productIndex On productId [ IdKey, Unique ];

}
