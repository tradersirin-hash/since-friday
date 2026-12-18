"""Checks an online demo from outside, the way a visitor reaches it. It only reads: nothing is changed.

    python tests/online/test_online.py https://<your demo>/

Without an address it checks http://127.0.0.1:52773, a container started without SF_PORTAL=1.

A hosting platform may answer first itself: it sends http to https, and it may tidy a path with ".." and
send the browser to the tidy one. The checks follow such redirects on the same host and judge the last answer.
"""
import http.client
import json
import sys
import unittest
from urllib.parse import urljoin, urlsplit

SITE = "http://127.0.0.1:52773"
REDIRECTS = (301, 302, 303, 307, 308)

# Everything of IRIS and SCO that a browser could reach, and a few ways to walk around the rule.
CLOSED = [
    "/csp/sys/UtilHome.csp",
    "/csp/sys/%25CSP.Portal.Home.zen",
    "/csp/sys/sec/%25CSP.UI.Portal.Users.zen",
    "/csp/sc/_DeepSee.UserPortal.Home.zen",
    "/csp/user/",
    "/csp/broker/",
    "/csp/documatic/%25CSP.Documatic.cls",
    "/csp/bin/Systems/Module.cxw",
    "/api/atelier/",
    "/api/mgmnt/",
    "/api/monitor/metrics",
    "/api/docdb/v1/",
    "/api/deepsee/v1/",
    "/api/SC/scdata/v1/",
    "/api/SC/scbi/v1/",
    "/ui/interop/",
    "/isc/studio/templates/",
    "//csp/sys/UtilHome.csp",
    "/sincefriday/../csp/sys/UtilHome.csp",
    "/sincefriday/%2e%2e/csp/sys/UtilHome.csp",
    "/sincefriday/..%2fcsp/sys/UtilHome.csp",
    "/sincefriday%2f..%2fcsp/sys/UtilHome.csp",
    "/SinceFriday/../csp/sys/UtilHome.csp",
    "/sincefriday;/../csp/sys/UtilHome.csp",
]


def send(method, url, body=None, headers=None):
    """One request to url with its path exactly as written. Header names in the answer are read in any case."""
    target = urlsplit(url)
    connection = (http.client.HTTPSConnection if target.scheme == "https" else http.client.HTTPConnection)(target.netloc, timeout=60)
    try:
        connection.putrequest(method, (target.path or "/") + (f"?{target.query}" if target.query else ""), skip_accept_encoding=True)
        for name, value in {"User-Agent": "since-friday-check", **(headers or {})}.items():
            connection.putheader(name, value)
        data = json.dumps(body).encode() if body is not None else b""
        if body is not None:
            connection.putheader("Content-Type", "application/json")
        connection.putheader("Content-Length", str(len(data)))
        connection.endheaders(data)
        answer = connection.getresponse()
        return answer.status, answer.headers, answer.read()
    finally:
        connection.close()


def ask(method, path, body=None, headers=None, follow=False):
    """Returns (status, headers, body, the addresses asked). With follow, a GET goes after redirects on the same host."""
    url = SITE + path
    asked = [url]
    while True:
        status, answer_headers, answer_body = send(method, url, body, headers)
        location = answer_headers.get("Location")
        if not (follow and method == "GET" and status in REDIRECTS and location) or len(asked) > 5:
            return status, answer_headers, answer_body, asked
        url = urljoin(url, location)
        if urlsplit(url).hostname != urlsplit(SITE).hostname:
            return status, answer_headers, answer_body, asked + [url]
        asked.append(url)


class Online(unittest.TestCase):
    def test_the_page_opens_with_the_note_for_visitors(self):
        status, _, body, _ = ask("GET", "/sincefriday/")
        self.assertEqual(status, 200)
        self.assertIn(b'id="online"', body)
        self.assertEqual(ask("GET", "/sincefriday/online.js")[0], 200)

    def test_the_root_leads_to_the_page(self):
        # Behind a platform the address may come back with http and go on to https; only the path is ours.
        for path in ("/", "/sincefriday"):
            with self.subTest(path=path):
                status, headers, _, _ = ask("GET", path)
                self.assertIn(status, REDIRECTS)
                self.assertTrue(urlsplit(headers.get("Location", "")).path.endswith("/sincefriday/"), dict(headers))
                status, _, body, asked = ask("GET", path, follow=True)
                self.assertEqual(status, 200, asked)
                self.assertIn(b'id="online"', body)

    def test_it_is_ready_with_the_recorded_weather(self):
        status, _, body, _ = ask("GET", "/sincefriday/api/v1/health")
        self.assertEqual(status, 200)
        health = json.loads(body)
        self.assertEqual((health["status"], health["weather"], health["production"]), ("ok", "ok", 1), health)

    def test_nothing_else_is_open(self):
        for path in CLOSED:
            for headers in ({}, {"User-Agent": "kube-probe/1.31", "X-Forwarded-For": "203.0.113.9"}):
                with self.subTest(path=path, headers=headers):
                    status, _, _, asked = ask("GET", path, headers=headers, follow=True)
                    self.assertIn(status, (400, 403, 404), f"{' -> '.join(asked)} answered {status}")

    def test_a_password_opens_nothing_more(self):
        # The page needs no account; an account that does not exist must not get further than the page.
        status, _, _, asked = ask("GET", "/csp/sys/UtilHome.csp", headers={"Authorization": "Basic U3VwZXJVc2VyOlNZUw=="}, follow=True)
        self.assertIn(status, (400, 403, 404), asked)

    def test_visitors_cannot_make_the_server_call_out(self):
        status, _, body, _ = ask("PUT", "/sincefriday/api/v1/settings/weatherSource", {"value": "live"})
        self.assertEqual(status, 400)
        self.assertIn("recorded weather", json.loads(body)["message"])


if __name__ == "__main__":
    if len(sys.argv) > 1 and sys.argv[1].startswith("http"):
        SITE = sys.argv.pop(1).rstrip("/")
    unittest.main()
