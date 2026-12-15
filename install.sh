#!/bin/sh
# Crew server: install or update with one command (as root):
#
#   curl -fsSL https://github.com/EmadNajafi/crew-server/releases/latest/download/install.sh | sudo sh
#
# Options (environment variables):
#   CREW_PORT=7700            UDP+TCP port
#   CREW_NAME="My Server"     name shown in the app (first install only)
#   CREW_ADDRESS=1.2.3.4      the address people will use (default: detected)
#   CREW_BASE=<url or dir>    where to get the files (default: GitHub release)
#
# Running it again updates the server and keeps accounts, channels and the
# certificate. It needs a 64-bit Linux with systemd (Ubuntu, Debian, ...).
set -eu

REPO="EmadNajafi/crew-server"
BASE="${CREW_BASE:-https://github.com/$REPO/releases/latest/download}"
PORT="${CREW_PORT:-7700}"
NAME="${CREW_NAME:-Crew}"
DATA=/var/lib/crew
BIN=/usr/local/bin/crew-server
UNIT=/etc/systemd/system/crew.service

say() { printf '%s\n' "$*"; }
die() { say "ERROR: $*" >&2; exit 1; }

[ "$(id -u)" = 0 ] || die "run as root (put sudo before sh)"
command -v systemctl >/dev/null 2>&1 || die "this server has no systemd"
case "$(uname -m)" in
    x86_64 | amd64) ARCH=x86_64 ;;
    *) die "only 64-bit x86 servers are supported for now (this is $(uname -m))" ;;
esac

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

# Download from a URL (curl or wget) or copy from a local folder.
fetch() {
    case "$BASE" in
        http://* | https://*)
            if command -v curl >/dev/null 2>&1; then
                curl -fsSL --retry 3 -o "$2" "$BASE/$1"
            elif command -v wget >/dev/null 2>&1; then
                wget -q -O "$2" "$BASE/$1"
            else
                die "need curl or wget"
            fi ;;
        *) cp "$BASE/$1" "$2" ;;
    esac
}

say "== Crew server installer"
say "downloading the server..."
fetch "crew-server-linux-$ARCH" "$TMP/crew-server" || die "download failed ($BASE)"
fetch "crew-server-linux-$ARCH.sha256" "$TMP/sum" || die "download failed (checksum)"
EXPECTED=$(cut -d' ' -f1 < "$TMP/sum")
ACTUAL=$(sha256sum "$TMP/crew-server" | cut -d' ' -f1)
[ "$EXPECTED" = "$ACTUAL" ] || die "the download is damaged (checksum mismatch); try again"
chmod 755 "$TMP/crew-server"
say "ok (checksum verified)"

# --- Service user and data ---
id crew >/dev/null 2>&1 || useradd --system --no-create-home --shell /usr/sbin/nologin crew

# Migrate a server installed under the project's first name.
if [ -f /etc/systemd/system/pazhvak.service ]; then
    say "migrating the old 'pazhvak' service"
    systemctl stop pazhvak 2>/dev/null || true
    systemctl disable pazhvak >/dev/null 2>&1 || true
    [ -d /var/lib/pazhvak ] && [ ! -e "$DATA" ] && mv /var/lib/pazhvak "$DATA"
    rm -f /etc/systemd/system/pazhvak.service /usr/local/bin/pazhvak-server
fi
# Migrate a server installed under the project's second name (Lion and Sun):
# the same data folder (accounts, channels, the certificate) and settings.
OLD_UNIT=/etc/systemd/system/lionsun.service
OLD_CLI=""
if [ -f "$OLD_UNIT" ]; then
    say "migrating the old 'lionsun' service to 'crew' (accounts, channels and the certificate are kept)"
    systemctl stop lionsun 2>/dev/null || true
    systemctl disable lionsun >/dev/null 2>&1 || true
    if [ -d /var/lib/lionsun ] && [ ! -e "$DATA" ]; then
        mv /var/lib/lionsun "$DATA"
    fi
    if [ ! -f "$UNIT" ]; then
        sed -e 's/LIONSUN_/CREW_/g' \
            -e 's#/var/lib/lionsun#/var/lib/crew#g' \
            -e 's#/usr/local/bin/lionsun-server#/usr/local/bin/crew-server#g' \
            -e 's/^User=lionsun$/User=crew/' -e 's/^Group=lionsun$/Group=crew/' \
            -e 's/^StateDirectory=lionsun$/StateDirectory=crew/' \
            -e 's/CREW_NAME=Lion and Sun"/CREW_NAME=Crew"/' \
            -e 's/Lion and Sun voice server/Crew voice server/' "$OLD_UNIT" > "$UNIT"
    fi
    rm -f "$OLD_UNIT" /usr/local/bin/lionsun-server
    id lionsun >/dev/null 2>&1 && userdel lionsun 2>/dev/null || true
    OLD_CLI=1
fi
mkdir -p "$DATA"
chown -R crew:crew "$DATA"
chmod 700 "$DATA"

if ss -tulnp 2>/dev/null | grep -E "[:.]$PORT " | grep -vq crew-server; then
    die "port $PORT is already used by another program (set CREW_PORT=...)"
fi

# --- Program and service ---
systemctl stop crew 2>/dev/null || true
install -m 0755 "$TMP/crew-server" "$BIN.new"
mv "$BIN.new" "$BIN"
# The server console: sudo crew help
"$BIN" --write-cli /usr/local/bin/crew || say "warning: couldn't install the crew command"
# The old command still works for people used to it: it runs the new one.
if [ -n "$OLD_CLI" ]; then
    printf '#!/bin/sh\n# Lion and Sun is now Crew: this runs the crew command.\nexec /usr/local/bin/crew "$@"\n' > /usr/local/bin/lionsun
    chmod 755 /usr/local/bin/lionsun
fi

if [ ! -f "$UNIT" ]; then
    cat > "$UNIT" <<EOF
[Unit]
Description=Crew voice server
After=network-online.target
Wants=network-online.target

[Service]
User=crew
Group=crew
Environment=CREW_DATA=$DATA
Environment=CREW_BIND=0.0.0.0:$PORT
Environment="CREW_NAME=$NAME"
ExecStart=$BIN
Restart=on-failure
RestartSec=3
# Small and contained: a few MB normally; hard cap so it can never starve
# other services on a small VPS.
MemoryMax=128M
NoNewPrivileges=yes
ProtectSystem=strict
ProtectHome=yes
PrivateTmp=yes
PrivateDevices=yes
ProtectKernelTunables=yes
ProtectKernelModules=yes
ProtectControlGroups=yes
RestrictSUIDSGID=yes
LockPersonality=yes
MemoryDenyWriteExecute=yes
ReadWritePaths=$DATA

[Install]
WantedBy=multi-user.target
EOF
fi
PORT=$(sed -n 's/^Environment=CREW_BIND=.*:\([0-9]*\)$/\1/p' "$UNIT" | head -1)
PORT=${PORT:-7700}

# --- Latest app for automatic updates (signed; the server only hands it out) ---
if fetch "manifest.json" "$TMP/manifest.json" 2>/dev/null && fetch "CrewSetup.exe" "$TMP/CrewSetup.exe" 2>/dev/null; then
    install -d -o crew -g crew -m 0755 "$DATA/update"
    install -o crew -g crew -m 0644 "$TMP/CrewSetup.exe" "$DATA/update/CrewSetup.exe.new"
    mv "$DATA/update/CrewSetup.exe.new" "$DATA/update/CrewSetup.exe"
    install -o crew -g crew -m 0644 "$TMP/manifest.json" "$DATA/update/manifest.json"
fi

# --- Firewall (only if one is active on this machine) ---
if command -v ufw >/dev/null 2>&1 && ufw status 2>/dev/null | grep -q "Status: active"; then
    ufw allow "$PORT/udp" >/dev/null && ufw allow "$PORT/tcp" >/dev/null
fi
if command -v firewall-cmd >/dev/null 2>&1 && firewall-cmd --state >/dev/null 2>&1; then
    firewall-cmd --permanent --add-port="$PORT/udp" >/dev/null && firewall-cmd --permanent --add-port="$PORT/tcp" >/dev/null
    firewall-cmd --reload >/dev/null
fi

systemctl daemon-reload
systemctl enable crew >/dev/null 2>&1
STARTED=$(date '+%Y-%m-%d %H:%M:%S')
systemctl restart crew
i=0
until systemctl is-active --quiet crew; do
    i=$((i + 1))
    [ $i -gt 20 ] && { journalctl -u crew -n 20 --no-pager; die "the server didn't start"; }
    sleep 0.5
done
sleep 1

# --- Address people will use ---
ADDR="${CREW_ADDRESS:-}"
if [ -z "$ADDR" ]; then
    ADDR=$(ip -4 route get 1.1.1.1 2>/dev/null | sed -n 's/.* src \([0-9.]*\).*/\1/p' | head -1)
    [ -n "$ADDR" ] || ADDR=$(hostname -I 2>/dev/null | cut -d' ' -f1)
fi
PRIVATE=""
case "$ADDR" in 10.* | 192.168.* | 172.1[6-9].* | 172.2[0-9].* | 172.3[01].* | 100.6[4-9].* | 100.[7-9][0-9].* | 100.1[01][0-9].* | 100.12[0-7].*) PRIVATE=1 ;; esac
[ "$PORT" = 7700 ] && SHOW="$ADDR" || SHOW="$ADDR:$PORT"

# The owner code (a new server) or the owner: asked from the server itself,
# for up to 20 s (a first start creates the certificate and the database and
# can be slow; reading the log once missed the code). The log is the
# fallback for servers older than the owner-code command.
CODE=""
OWNER=""
i=0
while [ $i -lt 40 ]; do
    ANS=$(/usr/local/bin/crew owner-code 2>/dev/null || true)
    CODE=$(printf '%s\n' "$ANS" | sed -n 's/^OWNER CODE: \([A-Z0-9-]*\).*/\1/p' | tail -1)
    OWNER=$(printf '%s\n' "$ANS" | sed -n 's/^owner: \(.*\)$/\1/p' | tail -1)
    [ -n "$CODE" ] || [ -n "$OWNER" ] && break
    LOG=$(journalctl -u crew --since "$STARTED" -o cat --no-pager 2>/dev/null || true)
    CODE=$(printf '%s\n' "$LOG" | sed -n 's/.*OWNER CODE: \([A-Z0-9-]*\).*/\1/p' | tail -1)
    OWNER=$(printf '%s\n' "$LOG" | sed -n 's/.*owner: \(.*\)$/\1/p' | tail -1)
    [ -n "$CODE" ] || [ -n "$OWNER" ] && break
    i=$((i + 1))
    sleep 0.5
done

say ""
say "=============================================================="
say "  Crew server is running"
say ""
say "  Server address:  $SHOW"
if [ -n "$CODE" ]; then
    say "  OWNER CODE:      $CODE"
    say ""
    say "  In the Crew app press \"I set up a new server\","
    say "  enter the address, this code, and the username and password"
    say "  you want. That account becomes the server's owner."
    say "  Keep the code private; it works once."
elif [ -n "$OWNER" ]; then
    say "  Owner:           $OWNER   (updated; accounts and data kept)"
fi
say ""
say "  Friends: \"+ Join a server\" with the address above."
say "  App download: https://github.com/$REPO/releases/latest/download/CrewSetup.exe"
say ""
say "  Open port $PORT for BOTH UDP and TCP in your hosting"
say "  provider's firewall panel, if it has one."
[ -n "$PRIVATE" ] && say "  NOTE: $ADDR looks like a private address. Use your server's public IP instead."
say "=============================================================="
say "Manage it: sudo crew help   (status, users, backups, update, uninstall...)"
say "Show the owner code again: sudo crew owner-code"
