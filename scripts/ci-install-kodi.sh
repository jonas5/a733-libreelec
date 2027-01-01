#!/usr/bin/env bash
# ==============================================================================
# Install Kodi standalone appliance GUI (DRM/KMS GBM + auto-launch systemd unit)
# + a733-libreelec overlays into the base Debian image built by orangepi-build.
# ==============================================================================
set -euo pipefail

KERNEL_SRC="${1:-kernel-src}"
OVERLAY_DIR="${2:-libreelec-overlay/overlay}"
BOARD_USER="${BOARD_USER:-orangepi}"

IMG=$(find "${KERNEL_SRC}/orangepi-build/output/images" -type f -name "*.img" | head -n 1 || true)
if [[ -z "${IMG}" || ! -f "${IMG}" ]]; then
    echo "[-] No .img found under ${KERNEL_SRC}/orangepi-build/output/images" >&2
    exit 1
fi

LOOP=$(sudo losetup --show -fP "${IMG}")
MNT="/mnt/ci_kodi_overlay"
cleanup() {
    sudo umount -lf "${MNT}/dev" "${MNT}/proc" "${MNT}/sys" 2>/dev/null || true
    sudo umount -lf "${MNT}" 2>/dev/null || true
    [ -n "${LOOP:-}" ] && sudo losetup -d "${LOOP}" 2>/dev/null || true
}
trap cleanup EXIT

PART="${LOOP}p1"
[ -b "$PART" ] || PART="${LOOP}p2"
sudo mkdir -p "${MNT}"
sudo mount "${PART}" "${MNT}"

# Mount pseudo-fs for chroot apt-get
sudo mount --bind /dev "${MNT}/dev"
sudo mount --bind /proc "${MNT}/proc"
sudo mount --bind /sys "${MNT}/sys"

# Ensure APT pin blocks stock Debian kernels before installing Kodi
if [[ -f "${OVERLAY_DIR}/etc/apt/preferences.d/99-no-debian-kernel.pref" ]]; then
    sudo mkdir -p "${MNT}/etc/apt/preferences.d"
    sudo cp -f "${OVERLAY_DIR}/etc/apt/preferences.d/99-no-debian-kernel.pref" "${MNT}/etc/apt/preferences.d/"
fi

echo "[*] Installing Kodi standalone appliance packages inside chroot..."
sudo chroot "${MNT}" /bin/bash -euo pipefail -c "
    export DEBIAN_FRONTEND=noninteractive
    apt-get update -o Acquire::Retries=3
    KODI_PKGS="kodi kodi-bin kodi-inputstream-adaptive alsa-utils dbus kbd libgbm1 libegl1 libgles2 mesa-utils ca-certificates curl"
    if ! apt-get install -y --no-install-recommends ${KODI_PKGS}; then
        echo "[*] Retrying Kodi install aligning trixie-backports pipewire/xkbcommon versions..."
        apt-get install -y --no-install-recommends \
            ${KODI_PKGS} \
            libpipewire-0.3-0t64/trixie-backports libspa-0.2-modules/trixie-backports \
            libxkbcommon0/trixie-backports libxkbcommon-x11-0/trixie-backports \
        || apt-get install -y --no-install-recommends --allow-downgrades -t trixie ${KODI_PKGS}
    fi
    apt-get clean
"

# Copy Kodi advancedsettings.xml & PowerVR/a733-config overlays
if [[ -f "${OVERLAY_DIR}/etc/kodi/advancedsettings.xml" ]]; then
    sudo mkdir -p "${MNT}/etc/skel/.kodi/userdata" "${MNT}/home/${BOARD_USER}/.kodi/userdata" "${MNT}/root/.kodi/userdata"
    sudo cp -f "${OVERLAY_DIR}/etc/kodi/advancedsettings.xml" "${MNT}/etc/skel/.kodi/userdata/"
    sudo cp -f "${OVERLAY_DIR}/etc/kodi/advancedsettings.xml" "${MNT}/home/${BOARD_USER}/.kodi/userdata/"
    sudo cp -f "${OVERLAY_DIR}/etc/kodi/advancedsettings.xml" "${MNT}/root/.kodi/userdata/"
fi

# Ensure board user has DRM/input/audio/tty permissions
sudo chroot "${MNT}" /bin/bash -euo pipefail -c "
    if id \"${BOARD_USER}\" >/dev/null 2>&1; then
        usermod -aG video,render,audio,input,tty,plugdev \"${BOARD_USER}\" || true
        chown -R \"${BOARD_USER}:${BOARD_USER}\" \"/home/${BOARD_USER}/.kodi\" 2>/dev/null || true
    fi
"

# Install and enable standalone Kodi auto-start systemd unit on tty1 (DRM/KMS GBM)
sudo tee "${MNT}/etc/systemd/system/kodi.service" >/dev/null << SVC_EOF
[Unit]
Description=Kodi Standalone Media Center (GBM/DRM-KMS)
After=systemd-user-sessions.service network.target sound.target powervr-load.service
Wants=network-online.target
Conflicts=getty@tty1.service

[Service]
User=${BOARD_USER}
Group=${BOARD_USER}
SupplementaryGroups=video render input audio
Type=simple
WorkingDirectory=/home/${BOARD_USER}
Environment=HOME=/home/${BOARD_USER}
StandardInput=null
StandardOutput=journal
StandardError=journal
ExecStartPre=+/usr/bin/chvt 1
ExecStart=/usr/bin/kodi --standalone --windowing=gbm --audio-backend=alsa
Restart=always
RestartSec=3
TimeoutStopSec=2

[Install]
WantedBy=multi-user.target
SVC_EOF

sudo chroot "${MNT}" /bin/bash -euo pipefail -c "
    systemctl disable getty@tty1.service 2>/dev/null || true
    systemctl enable kodi.service
"

# Copy latest a733-config if present
if [[ -f "${OVERLAY_DIR}/usr/local/bin/a733-config" ]]; then
    sudo mkdir -p "${MNT}/usr/local/bin"
    sudo cp -f "${OVERLAY_DIR}/usr/local/bin/a733-config" "${MNT}/usr/local/bin/a733-config"
    sudo chmod 0755 "${MNT}/usr/local/bin/a733-config"
fi

echo "[✓] Kodi GUI standalone auto-launch installed & enabled on tty1 (kodi.service)"
