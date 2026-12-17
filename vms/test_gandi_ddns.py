import io
import json
import os
import unittest
import urllib.error
from unittest.mock import call, patch

import gandi_ddns


class GandiDDNSTest(unittest.TestCase):
    @patch.dict(
        os.environ,
        {
            "CREDENTIALS_DIRECTORY": "/run/credentials/gandi-ddns.service",
            "GANDI_DDNS_DOMAIN": "aheymans.xyz",
            "GANDI_DDNS_NAMES": "home m900.home mj11.home",
            "GANDI_DDNS_TTL": "300",
        },
        clear=True,
    )
    @patch("pathlib.Path.read_text", return_value="test-token\n")
    @patch("gandi_ddns.public_ipv4", return_value="84.192.12.139")
    @patch("gandi_ddns.update_record", side_effect=[False, True, True])
    def test_main_updates_all_configured_names(self, update_record, public_ipv4, read_text):
        with patch("sys.stdout", new_callable=io.StringIO) as output:
            gandi_ddns.main()
        self.assertEqual(
            update_record.call_args_list,
            [
                call("84.192.12.139", "test-token", "aheymans.xyz", name, 300)
                for name in ("home", "m900.home", "mj11.home")
            ],
        )
        public_ipv4.assert_called_once_with()
        read_text.assert_called_once_with()
        self.assertIn("home.aheymans.xyz: 84.192.12.139 (unchanged)", output.getvalue())
        self.assertIn("m900.home.aheymans.xyz: 84.192.12.139 (updated)", output.getvalue())
        self.assertIn("mj11.home.aheymans.xyz: 84.192.12.139 (updated)", output.getvalue())

    @patch.dict(
        os.environ,
        {
            "CREDENTIALS_DIRECTORY": "/run/credentials/gandi-ddns.service",
            "GANDI_DDNS_DOMAIN": "aheymans.xyz",
            "GANDI_DDNS_NAMES": "home",
            "GANDI_DDNS_AAAA_NAMES": "home hermes",
            "GANDI_DDNS_TTL": "300",
        },
        clear=True,
    )
    @patch("pathlib.Path.read_text", return_value="test-token\n")
    @patch("gandi_ddns.public_ipv4", return_value="84.192.12.139")
    @patch("gandi_ddns.local_ipv6", return_value="2a02:1810:b422:d400:0:ff:fe00:15")
    @patch("gandi_ddns.update_record", return_value=False)
    def test_main_updates_aaaa_names_with_the_local_ipv6(self, update_record, *_):
        with patch("sys.stdout", new_callable=io.StringIO):
            gandi_ddns.main()
        v6 = "2a02:1810:b422:d400:0:ff:fe00:15"
        self.assertEqual(
            update_record.call_args_list,
            [
                call("84.192.12.139", "test-token", "aheymans.xyz", "home", 300),
                call(v6, "test-token", "aheymans.xyz", "home", 300, "AAAA"),
                call(v6, "test-token", "aheymans.xyz", "hermes", 300, "AAAA"),
            ],
        )

    @patch.dict(
        os.environ,
        {
            "CREDENTIALS_DIRECTORY": "/run/credentials/gandi-ddns.service",
            "GANDI_DDNS_DOMAIN": "aheymans.xyz",
            "GANDI_DDNS_NAMES": "home",
            "GANDI_DDNS_AAAA_NAMES": "home",
            "GANDI_DDNS_TTL": "300",
        },
        clear=True,
    )
    @patch("pathlib.Path.read_text", return_value="test-token\n")
    @patch("gandi_ddns.public_ipv4", return_value="84.192.12.139")
    @patch("gandi_ddns.local_ipv6", return_value=None)
    @patch("gandi_ddns.update_record", return_value=False)
    def test_missing_ipv6_leaves_aaaa_records_alone(self, update_record, *_):
        with patch("sys.stdout", new_callable=io.StringIO):
            gandi_ddns.main()
        self.assertEqual(update_record.call_count, 1)

    @patch("socket.socket")
    def test_local_ipv6_rejects_non_global_addresses(self, sock):
        sock.return_value.__enter__.return_value.getsockname.return_value = ("fd00::15", 0, 0, 0)
        self.assertIsNone(gandi_ddns.local_ipv6())
        sock.return_value.__enter__.return_value.getsockname.return_value = (
            "2a02:1810:b422:d400:0:ff:fe00:15", 0, 0, 0
        )
        self.assertEqual(gandi_ddns.local_ipv6(), "2a02:1810:b422:d400:0:ff:fe00:15")

    @patch("urllib.request.urlopen")
    def test_aaaa_record_url(self, urlopen):
        urlopen.side_effect = [urllib.error.HTTPError("u", 404, "nf", {}, None), io.BytesIO(b"")]
        self.assertTrue(
            gandi_ddns.update_record("2a02::15", "t", "aheymans.xyz", "hermes", 300, "AAAA")
        )
        self.assertTrue(urlopen.call_args.args[0].full_url.endswith("/records/hermes/AAAA"))

    @patch("urllib.request.urlopen")
    def test_unchanged_record_is_not_written(self, urlopen):
        urlopen.return_value = io.BytesIO(
            json.dumps({"rrset_values": ["84.192.12.139"], "rrset_ttl": 300}).encode()
        )
        self.assertFalse(
            gandi_ddns.update_record("84.192.12.139", "test-token", "aheymans.xyz", "home", 300)
        )
        self.assertEqual(urlopen.call_count, 1)

    @patch("urllib.request.urlopen")
    def test_changed_address_updates_only_the_home_a_record(self, urlopen):
        urlopen.side_effect = [
            io.BytesIO(json.dumps({"rrset_values": ["87.67.163.212"], "rrset_ttl": 1800}).encode()),
            io.BytesIO(b""),
        ]
        self.assertTrue(
            gandi_ddns.update_record("84.192.12.139", "test-token", "aheymans.xyz", "home", 300)
        )
        request = urlopen.call_args.args[0]
        self.assertEqual(request.method, "PUT")
        self.assertEqual(
            request.full_url,
            "https://api.gandi.net/v5/livedns/domains/aheymans.xyz/records/home/A",
        )
        self.assertEqual(
            json.loads(request.data), {"rrset_values": ["84.192.12.139"], "rrset_ttl": 300}
        )

    @patch("urllib.request.urlopen")
    def test_private_addresses_are_rejected(self, urlopen):
        urlopen.side_effect = [io.BytesIO(b"127.0.0.1"), io.BytesIO(b"192.168.0.11")]
        with self.assertRaises(RuntimeError):
            gandi_ddns.public_ipv4()

    @patch("urllib.request.urlopen")
    def test_public_ip_lookup_has_a_fallback(self, urlopen):
        urlopen.side_effect = [urllib.error.URLError("offline"), io.BytesIO(b"84.192.12.139\n")]
        self.assertEqual(gandi_ddns.public_ipv4(), "84.192.12.139")


if __name__ == "__main__":
    unittest.main()
