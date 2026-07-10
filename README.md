# NDI OpenVPN Manager

A lightweight web management interface and installer for OpenVPN Community Edition on Rocky Linux 10.

## Features

- OpenVPN Community Edition full-tunnel setup
- TCP/443 server profile
- EasyRSA PKI setup
- User creation and `.ovpn` download
- Active / Disabled users
- Enable / Disable users
- Revoke and remove users from manager list
- Connected clients view
- Audit log
- Backup download
- HTTP Basic Auth

Powered by OpenVPN Community Edition.

## Supported OS

- Rocky Linux 10

## Quick install

```bash
git clone https://github.com/YOUR_ORG/ndi-openvpn-manager.git
cd ndi-openvpn-manager
bash install.sh
```

The installer will ask for:

- Web admin username
- Web admin password
- Initial VPN client name

## AWS Security Group

Recommended inbound rules:

```text
TCP 22   your public IP /32
TCP 80   your public IP /32
TCP 443  VPN users / required source ranges
```

## Web UI

After install:

```text
http://SERVER_PUBLIC_IP/
```
![Dashboard](screenshots/dashboard.png)

## Useful paths

```text
/etc/openvpn/server/server.conf
/etc/openvpn/easy-rsa
/etc/openvpn/client-configs/files
/opt/openvpn-manager
/var/log/openvpn-manager.log
/var/log/openvpn-status.log
```

## Upgrade

```bash
bash upgrade.sh
```

## Uninstall manager only

```bash
bash uninstall.sh
```

This removes only NDI OpenVPN Manager. It does not remove OpenVPN or existing VPN users.

## License / copyright

© 2026 NDI Bilişim Danışmanlık Hizmetleri. All rights reserved.

This project integrates with OpenVPN Community Edition and EasyRSA, which are distributed under their own respective open source licenses.
