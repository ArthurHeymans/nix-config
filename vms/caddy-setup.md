# Caddy on gmktec-g3

See [`caddy.nix`](caddy.nix) for the guest, routes, certificates and DDNS timer.

## Router and DNS

Keep the guest's static IP (`192.168.0.11`) outside the router's DHCP pool or
reserve it for the MAC in `caddy.nix`. Forward TCP 80 and 443 to Caddy; UDP 443
is optional for HTTP/3. Do not forward the backend ports. A records get the
WAN IPv4.

The Telenet modem has no IPv4 NAT loopback and no DNS setting, so the DDNS
timer also publishes AAAA records with Caddy's own SLAAC address (stable, from
its fixed MAC). LAN clients with IPv6 connect to it directly. The modem's IPv6
firewall has one rule, `caddy-https`: inbound TCP 443 to that address only.
Without it, outside IPv6 clients stall before falling back to IPv4. Update the
rule if Telenet changes the prefix. IPv4-only LAN clients
still cannot use the public names. See [Home Assistant setup](home-assistant-setup.md#proxy-and-dashboard)
for proxy trust and the Zigbee2MQTT dashboard.

## T3 Code from a phone

The T3 endpoints are public and use T3's own pairing, with no separate proxy
login. Create a fresh pairing link on each host:

```sh
# Run on m900:
t3 auth pairing create --ttl 10m --base-url https://m900.home.aheymans.xyz
# Run on mj11:
t3 auth pairing create --ttl 10m --base-url https://mj11.home.aheymans.xyz
```

Open the URL in your phone's browser or paste it into **Add environment** in
the T3 Code mobile app. Treat pairing links as passwords. The public HTTPS
origins also work from `app.t3.codes`; the backend `.local` names are LAN-only.

## DDNS and backups

Allow roughly ten minutes for a WAN address change to propagate; records
already cached with a longer TTL can take longer. To force a check, run
`sudo systemctl start gandi-ddns` in the guest.

Renew an expiring Gandi PAT in `secrets/caddy-credentials.yaml` through SOPS,
then redeploy the host. Limit its permissions to the necessary DNS zone where
possible.

Stop `microvm@caddy` before copying `/var/lib/microvms/caddy/var.img` for backup.

Run DDNS unit tests from the checkout:

```sh
python3 -B -m unittest discover -s vms -p 'test_gandi_ddns.py' -v
```

## PXE / HTTP Netboot

The guest also runs `dnsmasq` in ProxyDHCP + TFTP mode (UDP `67`, `69`, `4011`)
alongside Telenet's DHCP server and serves the `netboot` NixOS image over LAN-only
HTTP at `http://192.168.0.11/netboot/`:

- `u-root` (`pxeboot`) and iPXE clients receive `http://192.168.0.11/netboot/netboot.ipxe`
  directly and fetch `bzImage` and `initrd` over HTTP.
- Standard BIOS and UEFI PXE clients chainload `undionly.kpxe` / `ipxe.efi` over
  TFTP and then boot the same HTTP script.
- Manual UEFI HTTP Boot can point directly to `http://192.168.0.11/netboot/ipxe.efi`.
