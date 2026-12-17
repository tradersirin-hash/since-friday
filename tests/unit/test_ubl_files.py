"""The UBL schemas are the published ones, and the samples belong together."""
import hashlib
import json
import re
import unittest
import xml.etree.ElementTree as ElementTree
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
XSD = ROOT / "ubl" / "xsd"
NAMES = {"cbc": "urn:oasis:names:specification:ubl:schema:xsd:CommonBasicComponents-2",
         "cac": "urn:oasis:names:specification:ubl:schema:xsd:CommonAggregateComponents-2"}


class UblFiles(unittest.TestCase):
    def test_schemas_are_unchanged(self):
        sums = dict(reversed(line.split("  ")) for line in (XSD / "SHA256SUMS").read_text(encoding="utf-8").splitlines())
        self.assertEqual({path.relative_to(XSD).as_posix() for path in XSD.rglob("*.xsd")}, {name.removeprefix("./") for name in sums})
        for name, expected in sums.items():
            self.assertEqual(hashlib.sha256((XSD / name).read_bytes()).hexdigest(), expected, name)

    def test_every_schema_that_is_named_is_there(self):
        for path in XSD.rglob("*.xsd"):
            for name in re.findall(r'schemaLocation="([^"]+)"', path.read_text(encoding="utf-8")):
                self.assertTrue((path.parent / name).is_file(), f"{name} in {path.name}")

    def test_samples_belong_together(self):
        advice, receipt = (ElementTree.parse(ROOT / "ubl" / "samples" / name).getroot() for name in ("despatch-advice.xml", "receipt-advice.xml"))
        self.assertEqual(receipt.findtext("cac:DespatchDocumentReference/cbc:ID", namespaces=NAMES), advice.findtext("cbc:ID", namespaces=NAMES))
        sent = [(line.findtext("cbc:ID", namespaces=NAMES), int(line.findtext("cbc:DeliveredQuantity", namespaces=NAMES))) for line in advice.findall("cac:DespatchLine", NAMES)]
        self.assertEqual(advice.findtext("cbc:LineCountNumeric", namespaces=NAMES), str(len(sent)))
        came = []
        for line in receipt.findall("cac:ReceiptLine", NAMES):
            units = {name: int(line.findtext(f"cbc:{name}Quantity", "0", NAMES)) for name in ("Received", "Short", "Oversupply")}
            came.append((line.findtext("cac:DespatchLineReference/cbc:LineID", namespaces=NAMES), units["Received"] + units["Short"] - units["Oversupply"]))
        self.assertEqual(came, sent)

    def test_one_version_everywhere(self):
        module = re.search(r"<Version>([^<]+)</Version>", (ROOT / "module.xml").read_text(encoding="utf-8"))[1]
        self.assertEqual(json.loads((ROOT / "web" / "openapi.json").read_text(encoding="utf-8"))["info"]["version"], module)


if __name__ == "__main__":
    unittest.main()
