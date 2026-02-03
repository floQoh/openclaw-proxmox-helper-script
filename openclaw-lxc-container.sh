#!/usr/bin/env bash
set -euo pipefail

# =======================
# Konfiguration (Defaults)
# =======================
CTID="${CTID:-2210}"
HOSTNAME="${HOSTNAME:-openclaw-sbx}"

# CT Ressourcen (wichtig gegen OOM)
MEM_MB="${MEM_MB:-6144}"      # 6 GB
SWAP_MB="${SWAP_MB:-0}"
CORES="${CORES:-2}"
DISK_GB="${DISK_GB:-16}"      # etwas mehr Luft

# Netzwerk
BRIDGE="${BRIDGE:-vmbr0}"
IPCONF="${IPCONF:-dhcp}"      # oder "192.168.1.50/24"
GW="${GW:-}"                  # nur nötig bei statischer IP

# Installer
INSTALL_URL="${INSTALL_URL:-https://openclaw.ai/install.sh}"

# Docker-Isolation + Ressourcen
DOCKER_MEM="${DOCKER_MEM:-4g}"                 # Container Memory
NODE_HEAP_MB="${NODE_HEAP_MB:-3072}"           # V8 Heap in MB
PIDS_LIMIT="${PIDS_LIMIT:-512}"
TMPFS_TMP="${TMPFS_TMP:-512m}"

# Safety: Wenn CTID existiert, abbrechen (statt rumzufummeln)
FAIL_IF_EXISTS="${FAIL_IF_EXISTS:-1}"          # 1=abbrechen, 0=destroy+neu
AUTO_DESTROY="${AUTO_DESTROY:-0}"              # nur wenn FAIL_IF_EXISTS=0

die() { echo "[!] $*" >&2; exit 1; }

require_cmd() {
  command -v "$1" >/dev/null 2>&1 || die "Command fehlt: $1 (bist du auf Proxmox Host?)"
}

require_cmd pvesm
require_cmd pveam
require_cmd pct

echo "[i] Proxmox OpenClaw Sandbox Setup"
echo "    CTID=${CTID}, HOSTNAME=${HOSTNAME}, MEM_MB=${MEM_MB}, DOCKER_MEM=${DOCKER_MEM}, NODE_HEAP_MB=${NODE_HEAP_MB}"

# ===========================
# Storage automatisch ermitteln
# ===========================
TEMPLATE_STORAGE="$(pvesm status -content vztmpl 2>/dev/null | awk 'NR>1 {print $1}' | head -n1 || true)"
ROOTFS_STORAGE="$(pvesm status -content rootdir 2>/dev/null | awk 'NR>1 {print $1}' | head -n1 || true)"

[[ -n "${TEMPLATE_STORAGE}" ]] || die "Kein Storage gefunden, der 'vztmpl' (Templates) unterstützt."
[[ -n "${ROOTFS_STORAGE}" ]]  || die "Kein Storage gefunden, der 'rootdir' (CT RootFS) unterstützt."

echo "[i] Template-Storage: ${TEMPLATE_STORAGE}"
echo "[i] RootFS-Storage:   ${ROOTFS_STORAGE}"

# ===========================
# Debian Template finden
# ===========================
echo "[i] Update Template-Index ..."
pveam update >/dev/null

echo "[i] Ermittle neuestes Debian 12 Template ..."
TEMPLATE="$(pveam available | awk '/debian-12-standard_.*_amd64\.tar\.zst$/ {print $2}' | sort -V | tail -n1)"
[[ -n "${TEMPLATE}" ]] || die "Kein 'debian-12-standard_*_amd64.tar.zst' in pveam available gefunden."

echo "[i] Verwende Template: ${TEMPLATE}"

# Template downloaden falls nötig
if ! pveam list "${TEMPLATE_STORAGE}" 2>/dev/null | awk '{print $1}' | grep -qx "${TEMPLATE}"; then
  echo "[i] Lade Template nach ${TEMPLATE_STORAGE}: ${TEMPLATE}"
  pveam download "${TEMPLATE_STORAGE}" "${TEMPLATE}"
else
  echo "[i] Template ist bereits auf ${TEMPLATE_STORAGE} vorhanden."
fi

# ===========================
# Existenz-Check CTID
# ===========================
if pct status "${CTID}" >/dev/null 2>&1; then
  if [[ "${FAIL_IF_EXISTS}" == "1" ]]; then
    die "CTID ${CTID} existiert bereits. Entweder löschen oder CTID ändern: CTID=2301 ./openclaw-proxmox-sandbox.sh"
  fi

  if [[ "${AUTO_DESTROY}" == "1" ]]; then
    echo "[i] CTID ${CTID} existiert – destroy aktiv. Stoppe & zerstöre ..."
    pct stop "${CTID}" >/dev/null 2>&1 || true
    pct destroy "${CTID}"
  else
    die "CTID ${CTID} existiert bereits. Setze FAIL_IF_EXISTS=0 AUTO_DESTROY=1 zum Auto-Cleanup."
  fi
fi

# ===========================
# Netzwerk-Definition
# ===========================
NET0="name=eth0,bridge=${BRIDGE},ip=${IPCONF}"
if [[ -n "${GW}" ]]; then
  NET0="${NET0},gw=${GW}"
fi

# ===========================
# CT erstellen
# ===========================
echo "[i] Erstelle unprivilegierten LXC CTID=${CTID} (${HOSTNAME}) ..."
pct create "${CTID}" "${TEMPLATE_STORAGE}:vztmpl/${TEMPLATE}" \
  --hostname "${HOSTNAME}" \
  --unprivileged 1 \
  --cores "${CORES}" \
  --memory "${MEM_MB}" \
  --swap "${SWAP_MB}" \
  --net0 "${NET0}" \
  --rootfs "${ROOTFS_STORAGE}:${DISK_GB}" \
  --features "nesting=1,keyctl=1" \
  --onboot 0 \
  --start 0

echo "[i] Starte CT ${CTID} ..."
pct start "${CTID}"
sleep 4

# ===========================
# Docker im CT installieren
# ===========================
echo "[i] Installiere Docker im CT ..."
pct exec "${CTID}" -- bash -lc '
  set -euo pipefail
  export DEBIAN_FRONTEND=noninteractive
  apt-get update
  apt-get install -y --no-install-recommends ca-certificates curl docker.io
  systemctl enable --now docker
  docker --version
'

# ===========================
# OpenClaw in Docker ausführen (mit RAM/Heap richtig gesetzt)
# ===========================
echo "[i] Starte OpenClaw Installer im isolierten Docker-Container (im CT) ..."
pct exec "${CTID}" -- bash -lc "
  set -euo pipefail

  docker run --rm -t \
    --name openclaw-installer \
    --security-opt no-new-privileges:true \
    --pids-limit ${PIDS_LIMIT} \
    --memory ${DOCKER_MEM} \
    --tmpfs /tmp:rw,nosuid,nodev,size=${TMPFS_TMP} \
    -e DEBIAN_FRONTEND=noninteractive \
    -e NODE_OPTIONS='--max-old-space-size=${NODE_HEAP_MB}' \
    debian:12-slim bash -lc '
      set -euo pipefail
      apt-get update
      apt-get install -y --no-install-recommends ca-certificates curl bash git
      echo \"[container] Lade & starte Installer: ${INSTALL_URL}\"
      curl -fsSL \"${INSTALL_URL}\" | bash
    '
"

cat <<EOF

If you are happy with that helper skrikt: 
byemeacoffe: https://www.buymeacoffee.com/flo0oh

Wichtige Befehle:
- CT betreten:     pct enter ${CTID}
- Docker Status:   pct exec ${CTID} -- docker ps -a
- CT stoppen:      pct stop ${CTID}
- CT löschen:      pct destroy ${CTID}

Tuning (falls nötig):
- mehr CT RAM:     MEM_MB=8192 ./openclaw-proxmox-sandbox.sh
- mehr Docker RAM: DOCKER_MEM=6g NODE_HEAP_MB=4096 ./openclaw-proxmox-sandbox.sh

EOF
