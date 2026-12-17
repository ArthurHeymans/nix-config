# Hermes diagnostics setup

Deploy [`hermes.nix`](hermes.nix) on gmktec-g3 and the
[diagnostic account](../modules/hermes-diagnostics.nix) on the target hosts.
The SSH restrictions still allow an ordinary unprivileged shell: this is not
strictly read-only access. The journal may contain secrets.

## Tailscale enrollment and policy

Before enrolling Hermes, edit your tailnet policy. Add `tag:hermes` and
`tag:managed` to `tagOwners`, owned by your administrator identity. Tag the
intended destination machines `tag:managed` (review any identity-based access
that tagging changes). Add this grant:

```json
{
  "src": ["tag:hermes"],
  "dst": ["tag:managed"],
  "ip": ["tcp:22"]
}
```

Grants and ACLs are additive. Remove/narrow any existing broad rules that also
allow `tag:hermes` to reach other machines or ports; this grant does not override
those rules. Review inbound access to Hermes too. Tailnet rules do not restrict
its existing LAN or internet access.

On gmktec-g3, after deploying and starting the VM:

```sh
ssh arthur@192.168.0.8 \
  'sudo tailscale up --advertise-tags=tag:hermes --accept-routes=false --ssh=false'
```

Complete the interactive login as the tailnet administrator. Enable MagicDNS
so the host names listed in Hermes's diagnostic skill resolve.

## Hermes Mobile

The Hermes Mobile app (Android: `ai.nousresearch.hermes.mobile`) talks to the
gateway's Webapp listener. The Caddy guest publishes it at
`https://hermes.aheymans.xyz`; the VM firewall admits port 9120 only from
Caddy (`192.168.0.11`). Configure the listener on the VM:

```sh
hermes config set webapp.enabled true
hermes config set webapp.host 192.168.0.8
hermes config set webapp.port 9120
hermes config set dashboard.trusted_proxies '["192.168.0.11"]'
```

A public URL engages the Webapp sign-in gate, which fails closed. Use Nous
Portal OAuth: it admits only the Nous account that registered the Webapp, so
that account effectively holds a root shell on this VM. Enable MFA on it.

```sh
hermes auth add nous
hermes webapp register --public-url https://hermes.aheymans.xyz
sudo systemctl restart hermes-gateway
hermes webapp --status
curl -s https://hermes.aheymans.xyz/api/status | jq '.auth_required, .auth_providers'
```

Do not put a proxy login in front of the route; it breaks the apps' native
sign-in. Sign-ins are logged to `~/.hermes/logs/dashboard-auth.log`. Revoke
the registration at <https://portal.nousresearch.com/local-dashboards> and
run `hermes webapp --sign-out` to cut access.

The Nix wrapper disables lazy installs, so install the push-notification
connector explicitly. It lands in `~/.hermes/plugins` and survives redeploys:

```sh
hermes plugins install hermes-mobile-app-connector
hermes plugins enable hermes-mobile-app-connector
sudo systemctl restart hermes-gateway
```

In the app, choose **Connect to a Self-Hosted Server**, enter
`https://hermes.aheymans.xyz` under **Direct** (no port), and sign in with the
same Nous account. Pair notifications under **Settings → Notifications →
Instances**. At home the app reaches Caddy over IPv6
(see [Caddy setup](caddy-setup.md#router-and-dns)).

## T3 Code fleet

Hermes uses the T3 Code MCP server on `coding`
(`https://coding.tail19d694.ts.net:13443/mcp`), which reaches the other machines
through its linked environments, with full access. [`hermes-t3.nix`](hermes-t3.nix)
adds the server, a `t3-fleet` skill, and the daily `t3-mcp-maintain` job. T3 MCP
sign-ins expire after 30 days and cannot be refreshed, so the job signs in again ten
days before expiry. It gets a two-minute pairing code from `coding`, where Hermes's
SSH key can run only that command, and approves the sign-in itself. It also makes one
call through each reachable link, because links expire after 30 days without use.

To cut access, revoke the `Hermes Agent` client under **Settings → Sharing & access**
on `coding`, and remove the key entry from [`coding.nix`](coding.nix).

## Host-key verification

Provision trusted host keys in Hermes's `/home/arthur/.ssh/known_hosts`
before asking it to connect.
For each machine, obtain its public host key through an existing trusted SSH
connection or its local console:

```sh
sudo cat /etc/ssh/ssh_host_ed25519_key.pub
```

Add `HOSTNAME ssh-ed25519 PUBLIC_KEY` to Hermes's known_hosts, using the MagicDNS
name it will connect to. Do not trust an unverified `ssh-keyscan` result. Then
smoke-test from Hermes:

```sh
ssh hermes-diagnostics@HOSTNAME 'id; systemctl --failed; journalctl -b -n 30 --no-pager'
```

Conversational approval is not a security boundary. Verify that the chat
gateway only accepts your intended sender identities; its credentials and
allowlist are runtime configuration.

## Revocation and rotation

To revoke diagnostic access, remove the public key from the diagnostic-account
module and deploy to the target hosts. Disable/remove the Hermes node in the
Tailscale admin console as well. To rotate, generate a new dedicated key, encrypt
its private half using the `secrets/hermes-ssh-key.yaml` SOPS creation rule, update
the public file, and redeploy targets and gmktec-g3. SOPS restarts the credential
copy service when the secret changes; the VM reads the new file on subsequent
SSH connections.
