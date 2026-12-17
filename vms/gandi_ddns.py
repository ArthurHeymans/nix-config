"""Keep configured Gandi LiveDNS records aligned with this network's public addresses.

A records get the WAN IPv4. AAAA records get this host's own global IPv6 address, which
LAN clients reach directly, without the router's NAT.
"""

import ipaddress
import json
import os
import socket
import urllib.error
import urllib.request
from pathlib import Path


def public_ipv4():
    for endpoint in ("https://api.ipify.org", "https://ipv4.icanhazip.com"):
        try:
            with urllib.request.urlopen(endpoint, timeout=15) as response:  # noqa: S310 (fixed HTTPS URLs)
                address = ipaddress.IPv4Address(response.read(128).decode().strip())
            if address.is_global:
                return str(address)
        except (OSError, ValueError):
            continue
    raise RuntimeError("Could not determine a public IPv4 address")


def local_ipv6():
    """The global IPv6 source address this host uses; connecting a UDP socket sends nothing."""
    try:
        with socket.socket(socket.AF_INET6, socket.SOCK_DGRAM) as sock:
            sock.connect(("2001:4860:4860::8888", 53))
            address = ipaddress.IPv6Address(sock.getsockname()[0])
    except (OSError, ValueError):
        return None
    return str(address) if address.is_global else None


def update_record(address, token, domain, name, ttl, rrtype="A"):
    url = f"https://api.gandi.net/v5/livedns/domains/{domain}/records/{name}/{rrtype}"

    def request(method, data=None):
        req = urllib.request.Request(
            url,
            method=method,
            headers={
                "Authorization": f"Bearer {token}",
                "Content-Type": "application/json",
            },
            data=None if data is None else json.dumps(data).encode(),
        )
        try:
            with urllib.request.urlopen(req, timeout=30) as response:  # noqa: S310 (fixed HTTPS API)
                body = response.read()
                return json.loads(body) if body else None
        except urllib.error.HTTPError as error:
            if method == "GET" and error.code == 404:
                return None
            raise RuntimeError(f"Gandi {method} failed: HTTP {error.code}") from None

    desired = {"rrset_values": [address], "rrset_ttl": ttl}
    current = request("GET")
    if current and all(current.get(key) == value for key, value in desired.items()):
        return False
    request("PUT", desired)
    return True


def main():
    token = (Path(os.environ["CREDENTIALS_DIRECTORY"]) / "gandi-token").read_text().strip()
    domain = os.environ["GANDI_DDNS_DOMAIN"]
    names = os.environ["GANDI_DDNS_NAMES"].split()
    ttl = int(os.environ["GANDI_DDNS_TTL"])
    address = public_ipv4()
    for name in names:
        changed = update_record(address, token, domain, name, ttl)
        print(f"{name}.{domain}: {address} ({'updated' if changed else 'unchanged'})")

    aaaa_names = os.environ.get("GANDI_DDNS_AAAA_NAMES", "").split()
    if not aaaa_names:
        return
    address6 = local_ipv6()
    if address6 is None:
        print("No global IPv6 address; AAAA records left unchanged")
        return
    for name in aaaa_names:
        changed = update_record(address6, token, domain, name, ttl, "AAAA")
        print(f"{name}.{domain}: {address6} ({'updated' if changed else 'unchanged'})")


if __name__ == "__main__":
    main()
