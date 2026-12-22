#!/usr/bin/env bash
# Installe (ou met à jour) le serveur du foyer sur un Raspberry Pi ou tout
# autre Linux avec systemd. À lancer avec sudo, depuis ce dossier.
# Guide : docs/fork/partage.md
set -euo pipefail

VERSION=0.40.6
PORT=8090
APP=/opt/foyer
DATA=/var/lib/foyer
HERE=$(cd "$(dirname "$0")" && pwd)

[ "$(id -u)" = 0 ] || { echo "À lancer avec sudo : sudo ./install.sh"; exit 1; }

case "$(uname -m)" in
  aarch64 | arm64) ARCH=arm64 ;;
  armv7l) ARCH=armv7 ;;
  x86_64) ARCH=amd64 ;;
  *) echo "Processeur non pris en charge : $(uname -m)"; exit 1 ;;
esac

echo "1/4 Outils nécessaires"
missing=()
for tool in curl unzip qrencode; do
  command -v "$tool" >/dev/null || missing+=("$tool")
done
if [ ${#missing[@]} -gt 0 ]; then
  apt-get update -qq
  apt-get install -y -qq "${missing[@]}"
fi

echo "2/4 PocketBase $VERSION ($ARCH)"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
zip="pocketbase_${VERSION}_linux_${ARCH}.zip"
url="https://github.com/pocketbase/pocketbase/releases/download/v$VERSION"
curl -fsSL -o "$tmp/$zip" "$url/$zip"
curl -fsSL -o "$tmp/checksums.txt" "$url/checksums.txt"
(cd "$tmp" && grep " $zip\$" checksums.txt | sha256sum -c --quiet -)
unzip -q "$tmp/$zip" pocketbase -d "$tmp"

echo "3/4 Installation"
id foyer >/dev/null 2>&1 ||
  useradd --system --home-dir "$DATA" --shell /usr/sbin/nologin foyer
install -d -o foyer -g foyer -m 700 "$DATA"
systemctl stop foyer 2>/dev/null || true
install -d "$APP"
install -m 755 "$tmp/pocketbase" "$APP/pocketbase"
for dir in pb_hooks pb_migrations; do
  install -d "$APP/$dir"
  install -m 644 "$HERE/$dir"/* "$APP/$dir/"
done

cat >/etc/systemd/system/foyer.service <<UNIT
[Unit]
Description=Serveur du foyer (OpenNutriTracker)
After=network-online.target
Wants=network-online.target

[Service]
User=foyer
ExecStart=$APP/pocketbase serve --http=0.0.0.0:$PORT --dir=$DATA/pb_data --hooksDir=$APP/pb_hooks --migrationsDir=$APP/pb_migrations --hooksWatch=false
Restart=always
RestartSec=5
NoNewPrivileges=true
ProtectSystem=strict
ProtectHome=true
PrivateTmp=true
ReadWritePaths=$DATA

[Install]
WantedBy=multi-user.target
UNIT

cat >/usr/local/bin/foyer-invitation <<INVITE
#!/usr/bin/env bash
# Affiche une invitation qui crée un nouveau foyer. L'adresse du Pi à donner
# aux téléphones peut être précisée : foyer-invitation 10.147.17.5
set -euo pipefail
[ "\$(id -u)" = 0 ] || exec sudo "\$0" "\$@"
code=\$(runuser -u foyer -- $APP/pocketbase first-invite \\
  --dir=$DATA/pb_data --hooksDir=$APP/pb_hooks \\
  --migrationsDir=$APP/pb_migrations --dev=false 2>&1 |
  grep -oE '\\b[A-Z2-9]{10}\$' | tail -n 1)
address="http://\${1:-\$(hostname -I | awk '{print \$1}')}:$PORT"
qrencode -t ANSIUTF8 "ont-household://join?u=\$address&c=\$code"
echo "Adresse : \$address"
echo "Code    : \$code   (une seule fois, dans les 48 heures)"
INVITE
chmod 755 /usr/local/bin/foyer-invitation

systemctl daemon-reload
systemctl enable --quiet foyer
systemctl start foyer

echo "4/4 Vérification"
for _ in $(seq 30); do
  if curl -fs "http://127.0.0.1:$PORT/api/household/info" >/dev/null; then
    echo
    echo "Le serveur tourne."
    echo "Pour le premier téléphone : sudo foyer-invitation"
    exit 0
  fi
  sleep 1
done
echo "Le serveur ne répond pas. Voir : journalctl -u foyer -n 50"
exit 1
