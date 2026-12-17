# OASIS UBL 2.1 with InterSystems IRIS: a working example

A supplier sends a **DespatchAdvice**, the packing list of a truck. It becomes an expected truck with its lines in Supply Chain Orchestrator. When the truck is booked in, the supplier gets a **ReceiptAdvice**: what came, what is short, what goes back and why. Nobody types the weekend trucks by hand, and the supplier gets the shortage in writing.

UBL 2.1 is also the standard ISO/IEC 19845:2015 and the version most partners send. Everything here uses classes that come with IRIS.

## Try it

```
curl -H "Content-Type: application/xml" --data-binary @ubl/samples/despatch-advice.xml http://localhost:52773/sincefriday/api/v1/despatch-advices
```

The answer names the truck:

```
{"truck":"a7783409-20c5-5eb8-b3fc-ceae458caa0b","document":"NPC-DA-20417","warnings":["150 x Milk Chocolate Truffles (12 ct) expires on 31 Dec, 17 days after it arrives: too late for a store"],"again":false}
```

Book it in on the page, or without lines if everything came as announced, and fetch the receipt:

```
curl -H "Content-Type: application/json" -d "{}" http://localhost:52773/sincefriday/api/v1/trucks/a7783409-20c5-5eb8-b3fc-ceae458caa0b/receipt
curl http://localhost:52773/sincefriday/api/v1/trucks/a7783409-20c5-5eb8-b3fc-ceae458caa0b/receipt
```

Or use folders. The production looks into `ubl/in` every five seconds and writes receipts to `ubl/out`:

```
docker compose cp ubl/samples/despatch-advice.xml sco:/opt/sincefriday/ubl/in/
docker compose exec sco ls ubl/in ubl/out ubl/refused
```

A document with a mistake goes to `ubl/refused`, next to a text file that says what is wrong.

[samples/despatch-advice.xml](samples/despatch-advice.xml) and [samples/receipt-advice.xml](samples/receipt-advice.xml) are one story: 12 candy canes are missing, and a lot of truffles is too old for a store and goes back.

## The way through the production

```
 POST /v1/despatch-advices ──► Since Friday UBL API ───┐
                                                       ├──► Since Friday UBL Trucks ──► SCO: shipment and lines
 ubl/in/*.xml ───────────────► Since Friday UBL Files ─┘

 truck booked in ────────────► Since Friday UBL API ──────► Since Friday UBL Receipts ──► ubl/out/RA-*.xml
```

The four items are part of SCO's default production, so every document can be followed under *Interoperability → View → Messages*.

| Class | What it does |
|---|---|
| [Document](../src/cls/SinceFriday/UBL/Document.cls) | Checks a UBL document against its schema and reads it. Knows nothing about trucks |
| [Schemas](../src/cls/SinceFriday/UBL/Schemas.cls) | Gives the parser the schemas from [xsd/](xsd/) and nothing else |
| [DespatchAdvice](../src/cls/SinceFriday/UBL/DespatchAdvice.cls) | Turns the document into a shipment |
| [ReceiptAdvice](../src/cls/SinceFriday/UBL/ReceiptAdvice.cls) | Writes the receipt and checks it against the schema before it leaves |
| [Service](../src/cls/SinceFriday/UBL/Service.cls), [FileService](../src/cls/SinceFriday/UBL/FileService.cls), [Process](../src/cls/SinceFriday/UBL/Process.cls), [FileOperation](../src/cls/SinceFriday/UBL/FileOperation.cls) | The items of the production |

**For your own project** take `Document`, `Schemas` and the folder `xsd`. For another document type, such as an Invoice, add its schema from OASIS to `xsd/maindoc`; the common schemas are the same. To send receipts by HTTP or SFTP instead of a folder, change the adapter of the operation.

```objectscript
set status = ##class(SinceFriday.UBL.Document).Read(stream, "DespatchAdvice", .tree)
write ##class(SinceFriday.UBL.Document).Text(tree, "cac:DespatchSupplierParty/cac:Party/cac:PartyName/cbc:Name")
```

## What goes where

| DespatchAdvice | SCO |
|---|---|
| `ID`, together with the supplier | `SupplyShipment.externalShipmentID`, and the id of the shipment |
| `DespatchSupplierParty`: `CustomerAssignedAccountID`, else the party's id or name | `supplierId`, `originLocationId` |
| `Shipment/Delivery/DeliveryLocation/ID`, else the id of `DeliveryCustomerParty` | has to be this warehouse, if it is there |
| `Delivery/EstimatedDeliveryPeriod`, `PromisedDeliveryPeriod` | `estimatedTimeOfArrival`, `committedTimeOfArrival` |
| `Delivery/RequestedDeliveryPeriod`, else the date on the purchase order | `requestedTimeOfArrival` |
| `Delivery/Despatch/ActualDespatchDate`, else `IssueDate` | `actualShipDate` |
| `CarrierParty`: id or name | `carrierId` |
| `DespatchLine/Item`: `BuyersItemIdentification`, else the name, else the GTIN | `SupplyShipmentLine.productId` |
| `DeliveredQuantity` in `EA`, `C62` or `H87` | `quantityShipped` |
| `OrderLineReference`, `OrderReference` | `purchaseOrderId`, `purchaseOrderLineId`, `purchaseOrderLineNumber` |
| `LotIdentification`: `LotNumberID` and `ExpiryDate`, else `BestBeforeDate` | `ProductInventory.lotNumber`, `expirationDate`, when the truck is booked in |

| What happened at the dock | ReceiptAdvice |
|---|---|
| Units that came off the truck | `ReceivedQuantity` |
| Fewer, or more, than announced | `ShortQuantity`, `OversupplyQuantity` |
| Of those that came, how many go back, and why | `RejectedQuantity`, `RejectReason` |
| Lots and dates as they were booked in | `LotIdentification` |
| The documents it belongs to | `DespatchDocumentReference`, `DespatchLineReference`, `OrderLineReference` |

Every truck can have a receipt, also one that nobody announced. Then it has no reference to a despatch advice, and it is not sent to `ubl/out` by itself.

## What is refused

A document is taken as a whole or not at all, and the answer lists everything that is wrong with it.

| Document | Answer |
|---|---|
| Not valid against the schema, another document type, another namespace, UBL 3 | 400 |
| Unknown supplier or item, another warehouse, no day of arrival | 400 |
| A quantity of zero, below zero, or not a whole number; a unit that is not a number of pieces | 400 |
| Any DTD, so also any external entity; a schema from another address | 400 |
| The same number with other content, or a shipment that SCO knows already | 409 |
| More than 1 MB | 413 |
| **The same document again** | 200 with `"again": true`, and still one truck |
| **A lot too old for a store on the day it arrives, or an unknown purchase order** | 200 with a warning: Sam decides |

## Good to know

- `%XML.XPATH.Document` looks like the shortest way to read such a document. It ignored the flags for validation and against DTDs when we tried it, and put a file of the server into the document through an external entity. `%XML.TextReader` respects them.
- A document can name any address in `xsi:schemaLocation`, and the parser opens it. `Schemas` is there to prevent that.
- `EnsLib.File.OutboundAdapter` adds to a file that exists. Set `Overwrite` for XML.
- A REST class needs `CONVERTINPUTSTREAM = 0` for XML. An XML document names its own encoding; converted before, an *ö* ends in "invalid byte".

## Limits

- Cases and pallets are refused, because the contest data does not say how many pieces are in one.
- Times are taken as local to the warehouse. A time zone in the document is ignored.
- Several lots on one line have no quantity for each in UBL 2.1, so the earliest expiry date counts for all. One line per lot is better.
- There is no digital signature and no check who sent a file. Between companies, put that in front: AS2, Peppol or a login.

The schemas in [xsd/](xsd/) are unchanged copies from [docs.oasis-open.org](https://docs.oasis-open.org/ubl/os-UBL-2.1/), with their notice in [xsd/NOTICE.txt](xsd/NOTICE.txt). The samples are invented; the supplier, the purchase order and the items in them are from the contest data.
