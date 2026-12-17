"""A supplier announces a truck with a UBL DespatchAdvice, Sam books it in, the supplier gets a ReceiptAdvice.
Runs like test_story.py, on a running Since Friday, and also resets it before and after.
"""
import re
import time
import unittest
import xml.etree.ElementTree as ElementTree
from pathlib import Path

from csv_oracle import Warehouse
from test_story import FRIDAY, MONDAY, ROOT, call, get

UBL = ROOT / "ubl"
SAMPLE = (UBL / "samples" / "despatch-advice.xml").read_text(encoding="utf-8")
NAMES = {"cbc": "urn:oasis:names:specification:ubl:schema:xsd:CommonBasicComponents-2",
         "cac": "urn:oasis:names:specification:ubl:schema:xsd:CommonAggregateComponents-2"}
LINE = re.compile(r"  <cac:DespatchLine>.*?</cac:DespatchLine>\n", re.S)


def changed(*pairs, number=None):
    """The sample with some text replaced, each piece once."""
    text = SAMPLE if number is None else SAMPLE.replace("NPC-DA-20417", number).replace("NPC-S-88213", f"S-{number}")
    for old, new in pairs:
        assert old in text, old
        text = text.replace(old, new, 1)
    return text


def announce(document, kind="application/xml"):
    return call("despatch-advices", document, kind=kind)


def trucks():
    return {row["document"]: row for row in get("handover")[1]["announced"]}


def values(node, path):
    return [found.text for found in node.findall(path, NAMES)]


class Ubl(unittest.TestCase):
    """The tests run in the order of their names."""

    @classmethod
    def setUpClass(cls):
        cls.data = Warehouse(ROOT / "dataset")
        assert call("reset", {})[0] == 200

    @classmethod
    def tearDownClass(cls):
        call("reset", {})

    def refused(self, document, words, expected=400):
        before = set(trucks())
        status, answer = announce(document)
        self.assertEqual(status, expected, answer)
        self.assertIn(words, answer["message"])
        self.assertEqual(set(trucks()), before, "a refused document must leave nothing behind")
        return answer["message"]

    def test_1_the_sample_becomes_a_truck(self):
        before = get("handover")[1]
        self.assertEqual(before["announced"], [])
        status, sample = call("despatch-advices/sample", raw=True)
        self.assertEqual((status, sample.decode()), (200, SAMPLE))
        status, answer = announce(SAMPLE)
        self.assertEqual((status, answer["again"]), (200, False), answer)
        self.assertEqual(answer["warnings"], ["150 x Milk Chocolate Truffles (12 ct) expires on 31 Dec, 17 days after it arrives: too late for a store"])
        truck = trucks()["NPC-DA-20417"]
        self.assertEqual((truck["units"], truck["facts"]["supplier"], truck["facts"]["due"]), (1010, "North Pole Confections", "2026-12-14"))
        self.assertEqual([(row["part"], row["quantity"], row["lotNumber"], row["expires"]) for row in truck["facts"]["load"]],
                         [("PART001", 140, "NPC-26-1203", "2028-06-30"), ("PART011", 420, "NPC-26-1188", "2027-07-09"),
                          ("PART007", 300, "NPC-26-1210", "2027-09-10"), ("PART007", 150, "NPC-26-0402", "2026-12-31")])
        # It is one more truck for the weekend, and nothing that is in the building already.
        after = get("handover")[1]
        self.assertEqual(after["numbers"], before["numbers"])
        self.assertEqual(call(f"trucks/{answer['truck']}/receipt")[0], 404)

    def test_2_twice(self):
        status, answer = announce(SAMPLE)
        self.assertEqual((status, answer["again"]), (200, True))
        # Other white space is still the same document.
        self.assertEqual(announce(re.sub(r">\s+<", "><", SAMPLE))[1]["again"], True)
        self.refused(changed((">140<", ">150<")), "came in before with other content", 409)
        self.assertEqual(len(trucks()), 1)

    def test_3_wrong_documents(self):
        ours = "urn:oasis:names:specification:ubl:schema:xsd:DespatchAdvice-2"
        number = 0
        for words, *pairs in (
            ("SCO does not know the supplier SUP-9999", ("SUP-0001", "SUP-9999"), ("<cbc:Name>North Pole Confections<", "<cbc:Name>SUP-9999<")),
            ("Line 1: SCO does not know the item PART999", ("PART001", "PART999")),
            ("Line 1: the quantity has to be a whole number from 1 to 999999, not 0", (">140<", ">0<")),
            ("not -5", (">140<", ">-5<")), ("not 1.5", (">140<", ">1.5<")), ("not 1000000", (">140<", ">1000000<")),
            ("Line 1: unit CS is not a number of pieces (use EA, C62 or H87)", ('unitCode="EA"', 'unitCode="CS"')),
            ("Line 1: the quantity has no unit", (' unitCode="EA"', "")),
            ("Line 1: its id is used twice", ("<cbc:ID>2</cbc:ID>", "<cbc:ID>1</cbc:ID>")),
            ("The delivery goes to LOC-WARE-777, and this is LOC-WARE-001", ("LOC-WARE-001", "LOC-WARE-777")),
            ("It does not say when the truck arrives", ("<cbc:EndDate>2026-12-14</cbc:EndDate>", "")),
            ("The document needs a number", ("NPC-DA-20417", " ")),
            ("Not valid against the UBL 2.1 schema", ("2028-06-30", "30/06/2028")), ("Not valid", ("2028-06-30", "2028-02-30")),
            ("Not valid", (">140<", "><")), ("Not valid", (">140<", ">many<")), ("Not valid", ("<cbc:IssueDate>2026-12-11</cbc:IssueDate>", "")),
            ("Not valid", ("<cbc:LineCountNumeric>4</cbc:LineCountNumeric>", "<cbc:Colour>red</cbc:Colour>")),
            ("This is UBL 3.0, only UBL 2 can be read", (">2.1<", ">3.0<")),
            ("This is not a UBL 2 DespatchAdvice. It starts with DespatchAdvice from urn:example:other", (ours, "urn:example:other")),
            ("from no namespace", (f'xmlns="{ours}"', "")),
            ("It starts with Order", ("<DespatchAdvice", "<Order"), ("</DespatchAdvice", "</Order"), (ours, ours.replace("DespatchAdvice", "Order"))),
            ("", ("</DespatchAdvice>", "")),
        ):
            with self.subTest(words=words, pairs=pairs):
                self.refused(changed(*pairs), words)
        for document in ("hello", "{}", "<a/>", "\x00\x01"):
            with self.subTest(document=document):
                self.refused(document, "")
        # Everything that is wrong, in one answer.
        message = self.refused(changed(("PART001", "PART999"), (">420<", ">0<")), "Line 1: SCO does not know the item PART999. Line 2:")
        self.assertIn("not 0", message)
        self.assertEqual(announce("")[0], 400)
        self.assertEqual(announce(SAMPLE, "text/plain")[0], 415)

    def test_4_hostile_documents(self):
        start = SAMPLE.index("<DespatchAdvice")
        head, body = SAMPLE[:start], SAMPLE[start:]
        for dtd, entity in (
            ('<!DOCTYPE DespatchAdvice [<!ENTITY x SYSTEM "file:///etc/passwd">]>\n', "&x;"), ('<!DOCTYPE DespatchAdvice SYSTEM "http://127.0.0.1:9/x.dtd">\n', "x"),
            ('<!DOCTYPE DespatchAdvice [<!ENTITY a "aaaaaaaaaa"><!ENTITY b "&a;&a;&a;&a;&a;&a;&a;&a;"><!ENTITY c "&b;&b;&b;&b;&b;&b;&b;&b;">]>\n', "&c;"), ("<!DOCTYPE DespatchAdvice>\n", "x")):
            with self.subTest(dtd=dtd):
                message = self.refused(head + dtd + body.replace("NPC-DA-20417", entity), "The document has a DTD")
                self.assertNotIn("root:", message)
        # The server must not call the address that a document names.
        for address in ("http://127.0.0.1:9/evil.xsd", "file:///etc/passwd", "../../../../etc/passwd"):
            with self.subTest(address=address):
                hint = f'<DespatchAdvice xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" xsi:schemaLocation="urn:example:evil {address}"'
                self.refused(changed(("<DespatchAdvice", hint)), "asks for a schema that is not part of UBL 2.1")
        deep = "<cac:Party><cac:AgentParty>" + "<cac:AgentParty>" * 20000 + "</cac:AgentParty>" * 20000 + "</cac:AgentParty></cac:Party>"
        self.refused(re.sub(r"<cac:Party>.*?</cac:Party>", deep, SAMPLE, count=1, flags=re.S), "nested too deep")
        started = time.monotonic()
        self.refused(changed(("<cbc:IssueTime>", "<!--" + "x" * 3000000 + "--><cbc:IssueTime>")), "up to 1 MB", 413)
        self.assertLess(time.monotonic() - started, 10)

    def test_5_unusual_but_right(self):
        # No expiry date and no lot, the place and the order left out, other words for the same unit, a supplier known by name only.
        text = changed((' unitCode="EA"', ' unitCode="H87"'), (' unitCode="EA"', ' unitCode="C62"'), number="PLAIN-1")
        text = re.sub(r"\s*<cac:ItemInstance>.*?</cac:ItemInstance>", "", text, flags=re.S)
        text = re.sub(r"\s*<cac:(DeliveryCustomerParty|DespatchSupplierParty)>.*?</cac:\1>", lambda found: "\n<cac:DespatchSupplierParty><cac:Party><cac:PartyName><cbc:Name>North Pole Confections</cbc:Name></cac:PartyName></cac:Party></cac:DespatchSupplierParty>" if "Supplier" in found[0] else "<cac:DeliveryCustomerParty/>", text, flags=re.S)
        status, answer = announce(text)
        self.assertEqual((status, answer["warnings"]), (200, []), answer)
        self.assertEqual({(row["lotNumber"], row["expires"]) for row in trucks()["PLAIN-1"]["facts"]["load"]}, {("", "")})
        # An order that SCO does not know is worth a second look, no more.
        status, answer = announce(changed(("43514eda-97a6-4de0-ab76-664fa560d554", "4711"), ("FedEx", "Süßwaren-Spedition Öztürk"), number="ÖRNEK-1"))
        self.assertEqual((status, answer["document"]), (200, "ÖRNEK-1"))
        self.assertIn("SCO has no purchase order 4711 for this supplier", answer["warnings"])
        self.assertEqual(trucks()["ÖRNEK-1"]["facts"]["carrier"], "Süßwaren-Spedition Öztürk")
        # Exactly 21 days is too late, 22 days is not.
        for expires, late in (("2027-01-04", 1), ("2027-01-05", 0)):
            status, answer = announce(changed(("2026-12-31", expires), number="DAY-" + expires))
            self.assertEqual((status, len(answer["warnings"])), (200, late), answer)
        # Encoded in another way, with a byte order mark.
        for number, encoding in (("U16-1", "utf-16"), ("LATIN-1", "iso-8859-1")):
            document = changed(('encoding="UTF-8"', f'encoding="{encoding.upper()}"'), ("FedEx", "Café"), number=number).encode(encoding)
            self.assertEqual(announce(document, "text/xml")[0], 200, encoding)
            self.assertEqual(trucks()[number]["facts"]["carrier"], "Café", encoding)
        self.assertEqual(len(trucks()), 7)

    def test_6_a_truck_that_sco_has_already(self):
        there = next(row["ID"] for row in self.data.trucks if row["SupplierId"] == "SUP-0001")
        self.refused(changed(("S-OTHER-1", there), number="OTHER-1"), "is in SCO already", 409)

    def test_7_booked_in_with_a_receipt(self):
        """The story of ubl/samples: 12 candy canes are short, and the old truffles go back."""
        self.assertEqual(call("day", {"date": MONDAY.isoformat()})[0], 200)
        truck = trucks()["NPC-DA-20417"]["facts"]["uid"]
        lines = [{"line": 10, "received": 128}, {"line": 20, "received": 420}, {"line": 30, "received": 300},
                 {"line": 40, "received": 150, "rejected": 150, "reason": "Expires 31 Dec, 17 days after it arrived: too late for a store"}]
        for words, wrong in (("Only 128 came", {"rejected": 129, "reason": "x"}), ("Say why 5 x Candy Canes (12 ct) go back", {"rejected": 5}), ("Not a number of units: 1.5", {"rejected": 1.5, "reason": "x"}),
                             ("Not a number of units: -1", {"received": -1}), ("Not a date: soon", {"expires": "soon"}), ("Line 99 is not on truck", {"line": 99}), ("PART002 is not on truck", {"line": 10, "part": "PART002"})):
            with self.subTest(words=words):
                status, answer = call(f"trucks/{truck}/receipt", {"lines": [{**lines[0], **wrong}, *lines[1:]]})
                self.assertEqual(status, 400)
                self.assertIn(words, answer["message"])
        self.assertEqual(call(f"trucks/{truck}/receipt")[0], 404)

        status, answer = call(f"trucks/{truck}/receipt", {"arrived": "2026-12-14 06:40:00", "lines": lines})
        self.assertEqual((status, answer["receipt"]), (200, {"number": "RA-A7783409", "received": 998, "short": 12, "rejected": 150, "over": 0}), answer)
        status, document = call(f"trucks/{truck}/receipt", raw=True)
        self.assertEqual(status, 200)
        self.assertEqual(document.decode().split(), (UBL / "samples" / "receipt-advice.xml").read_text(encoding="utf-8").split())

        # What went back is not in stock, and what is in stock releases the orders that the CSV files say.
        page = get("handover")[1]
        arrived = [("PART001", 128), ("PART011", 420), ("PART007", 300)]
        self.assertEqual(page["numbers"]["packable"]["part"], len(self.data.packable(MONDAY, arrived)))
        self.assertEqual(page["numbers"]["unshippable"]["whole"], self.data.units() + 848)
        self.assertEqual(trucks()["NPC-DA-20417"]["receipt"]["rejected"], 150)
        status, answer = call(f"trucks/{truck}/receipt", {})
        self.assertEqual((status, "booked in already" in answer["message"]), (400, True))
        # The supplier sends the document once more after the truck left.
        self.assertEqual(announce(SAMPLE)[1]["again"], True)
        if (UBL / "out").is_dir():
            sent = UBL / "out" / "RA-A7783409.xml"
            self.assertTrue(wait_for(lambda: sent.is_file() and sent.read_bytes() == document), "the production sends the same document")

    def test_8_every_quantity_on_one_receipt(self):
        truck = trucks()["DAY-2027-01-04"]["facts"]["uid"]
        lines = [{"line": 10, "received": 130, "rejected": 2, "reason": "Crushed, <wet> & \x01 cold 🥶"}, {"line": 20, "received": 430, "expires": "", "lotNumber": "ANOTHER"}, {"line": 30, "received": 0},
                 {"line": 40, "received": 100}, {"line": 40, "received": 60, "rejected": 10, "reason": "Open", "expires": "2027-03-01", "lotNumber": "SECOND"}]
        status, answer = call(f"trucks/{truck}/receipt", {"lines": lines})
        self.assertEqual((status, {**answer["receipt"], "number": ""}), (200, {"number": "", "received": 720, "short": 310, "rejected": 12, "over": 20}), answer)
        receipt = ElementTree.fromstring(call(f"trucks/{truck}/receipt", raw=True)[1])
        self.assertEqual(receipt.tag, "{urn:oasis:names:specification:ubl:schema:xsd:ReceiptAdvice-2}ReceiptAdvice")
        self.assertEqual(values(receipt, "cac:DespatchDocumentReference/cbc:ID"), ["DAY-2027-01-04"])
        self.assertEqual(values(receipt, "cac:Shipment/cac:Delivery/*"), ["2026-12-14", "07:00:00"])
        found = [[values(line, path) for path in ("cac:DespatchLineReference/cbc:LineID", "cbc:ReceivedQuantity", "cbc:ShortQuantity", "cbc:OversupplyQuantity", "cbc:RejectedQuantity", ".//cbc:LotNumberID", ".//cbc:ExpiryDate")]
                 for line in receipt.findall("cac:ReceiptLine", NAMES)]
        self.assertEqual(found, [[["1"], ["130"], ["10"], [], ["2"], ["NPC-26-1203"], ["2028-06-30"]], [["2"], ["430"], [], ["10"], [], ["ANOTHER"], []],
                                 [["3"], ["0"], ["300"], [], [], [], []], [["4"], ["160"], [], ["10"], ["10"], ["NPC-26-0402", "SECOND"], ["2027-01-04", "2027-03-01"]]])
        self.assertEqual(values(receipt, ".//cbc:RejectReason"), ["Crushed, <wet> &  cold 🥶", "Open"])

    def test_8_everything_as_announced(self):
        truck = trucks()["PLAIN-1"]["facts"]["uid"]
        status, answer = call(f"trucks/{truck}/receipt", {})
        self.assertEqual((status, answer["receipt"]["received"], answer["receipt"]["short"]), (200, 1010, 0))
        receipt = ElementTree.fromstring(call(f"trucks/{truck}/receipt", raw=True)[1])
        self.assertEqual(values(receipt, ".//cac:ItemInstance"), [])
        self.assertEqual([line.find("cbc:ReceivedQuantity", NAMES).get("unitCode") for line in receipt.findall("cac:ReceiptLine", NAMES)], ["H87", "C62", "EA", "EA"])

    def test_8_a_truck_that_nobody_announced(self):
        """Every truck can have a receipt, with the supplier's order line where SCO knows it."""
        changes = get("handover")[1]["changes"]
        facts = next(issue["facts"] for issue in changes["new"] + changes["worse"] + changes["open"] if issue.get("bookable"))
        load = facts["load"]
        lines = [{"part": row["part"], "received": row["quantity"]} for row in load] + [{"part": load[0]["part"], "received": 7, "expires": "2027-08-01", "lotNumber": "B"}]
        status, answer = call(f"trucks/{facts['uid']}/receipt", {"lines": lines})
        self.assertEqual((status, answer["receipt"]["over"], answer["receipt"]["short"]), (200, 7, 0), answer)
        receipt = ElementTree.fromstring(call(f"trucks/{facts['uid']}/receipt", raw=True)[1])
        self.assertEqual(values(receipt, "cac:DespatchDocumentReference"), [])
        self.assertEqual(len(values(receipt, "cac:ReceiptLine/cac:OrderLineReference/cac:OrderReference/cbc:ID")), len(load))
        self.assertEqual(values(receipt, ".//cbc:LotNumberID"), ["B"])

    @unittest.skipUnless((UBL / "in").is_dir(), "the folder is on the server")
    def test_9_the_folder(self):
        texts = {"good.xml": changed(number="FOLDER-1"), "bad one.xml": changed(("PART001", "PART999"), number="FOLDER-2"), "dtd.xml": "<!DOCTYPE a><a/>", "large.xml": "<!--" + "x" * 1100000 + "-->"}
        before = set((UBL / "refused").iterdir())
        for name, text in texts.items():
            waiting = UBL / "in" / (name + ".part")
            waiting.write_text(text, encoding="utf-8")
            waiting.rename(UBL / "in" / name)
        self.assertTrue(wait_for(lambda: not any((UBL / "in").glob("*.xml"))), "the folder must be empty in the end")
        self.assertTrue(wait_for(lambda: len(set((UBL / "refused").iterdir()) - before) == 6))
        new = sorted(set((UBL / "refused").iterdir()) - before)
        reasons = " ".join(path.read_text(encoding="utf-8") for path in new if path.suffix == ".txt")
        for words in ("SCO does not know the item PART999", "The document has a DTD", "up to 1 MB"):
            self.assertIn(words, reasons)
        self.assertIn("FOLDER-1", trucks())
        self.assertNotIn("FOLDER-2", trucks())
        for path in new:
            path.unlink()
        # The service looks once more after five seconds, finds nothing and refreshes the day. Let it begin:
        # the next request then waits for it, and no refresh is left over when the tests are done.
        time.sleep(8)

    def test_99_back_to_friday(self):
        """Documents that came in on Monday are gone on Friday, those of Friday stay, and nothing is booked in."""
        self.assertEqual(announce(changed(number="MONDAY-1"))[0], 200)
        self.assertEqual(call("day", {"date": FRIDAY.isoformat()})[0], 200)
        page = get("handover")[1]
        self.assertEqual({row["document"] for row in page["announced"]}, {"NPC-DA-20417", "PLAIN-1", "ÖRNEK-1", "DAY-2027-01-04", "DAY-2027-01-05", "U16-1", "LATIN-1"})
        self.assertEqual({row["receipt"] for row in page["announced"]}, {""})
        self.assertEqual(page["numbers"]["unshippable"]["whole"], self.data.units())
        self.assertEqual(call("reset", {})[0], 200)
        self.assertEqual(trucks(), {})


def wait_for(condition, seconds=60):
    end = time.monotonic() + seconds
    while time.monotonic() < end:
        if condition():
            return True
        time.sleep(0.5)
    return False


if __name__ == "__main__":
    unittest.main()
