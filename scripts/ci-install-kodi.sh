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

# Expand raw image so Kodi + deps + Cedar FFmpeg binaries fit comfortably
echo "[*] Expanding ${IMG} by +1536M for Kodi & Cedar zero-copy libs..."
sudo truncate -s +1536M "${IMG}"
if command -v sgdisk >/dev/null 2>&1; then sudo sgdisk -e "${IMG}" >/dev/null 2>&1 || true; fi
PART_NUM=$(sudo parted -ms "${IMG}" print | awk -F: 'END {print $1}')
sudo parted -s "${IMG}" resizepart "${PART_NUM}" 100% || true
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
sudo e2fsck -fy "${PART}" >/dev/null 2>&1 || true
sudo resize2fs "${PART}" >/dev/null 2>&1 || true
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
KODI_PKGS="kodi kodi-bin kodi-inputstream-adaptive alsa-utils dbus kbd libgbm1 libegl1 libgles2 mesa-utils ca-certificates curl"
sudo chroot "${MNT}" /bin/bash -euo pipefail -c '
    export DEBIAN_FRONTEND=noninteractive
    apt-get update -o Acquire::Retries=3
    if ! apt-get install -y --no-install-recommends $1; then
        echo "[*] Retrying Kodi install aligning trixie-backports pipewire/xkbcommon versions..."
        apt-get install -y --no-install-recommends $1             libpipewire-0.3-0t64/trixie-backports libspa-0.2-modules/trixie-backports             libxkbcommon0/trixie-backports libxkbcommon-x11-0/trixie-backports         || apt-get install -y --no-install-recommends --allow-downgrades -t trixie $1
    fi
    apt-get clean
' _ "${KODI_PKGS}"

# Install prebuilt stripped Cedar FFmpeg zero-copy binaries (no source code)
if [[ -d "${OVERLAY_DIR}/opt/ffmpeg-cedar/lib" ]]; then
    echo "[*] Installing prebuilt stripped Cedar FFmpeg zero-copy binaries..."
    sudo mkdir -p "${MNT}/opt/ffmpeg-cedar/lib"
    sudo cp -af "${OVERLAY_DIR}/opt/ffmpeg-cedar/lib/." "${MNT}/opt/ffmpeg-cedar/lib/"
    sudo ln -sf libavcodec.so.61.19.101 "${MNT}/opt/ffmpeg-cedar/lib/libavcodec.so.61"
    sudo ln -sf libavcodec.so.61.19.101 "${MNT}/opt/ffmpeg-cedar/lib/libavcodec.so"
    sudo ln -sf libavfilter.so.10.5.100 "${MNT}/opt/ffmpeg-cedar/lib/libavfilter.so.10"
    sudo ln -sf libavfilter.so.10.5.100 "${MNT}/opt/ffmpeg-cedar/lib/libavfilter.so"
    sudo ln -sf libavformat.so.61.7.103 "${MNT}/opt/ffmpeg-cedar/lib/libavformat.so.61"
    sudo ln -sf libavformat.so.61.7.103 "${MNT}/opt/ffmpeg-cedar/lib/libavformat.so"
    sudo ln -sf libavutil.so.59.39.100 "${MNT}/opt/ffmpeg-cedar/lib/libavutil.so.59"
    sudo ln -sf libavutil.so.59.39.100 "${MNT}/opt/ffmpeg-cedar/lib/libavutil.so"
    sudo ln -sf libswresample.so.5.3.100 "${MNT}/opt/ffmpeg-cedar/lib/libswresample.so.5"
    sudo ln -sf libswresample.so.5.3.100 "${MNT}/opt/ffmpeg-cedar/lib/libswresample.so"
    sudo ln -sf libswscale.so.8.3.100 "${MNT}/opt/ffmpeg-cedar/lib/libswscale.so.8"
    sudo ln -sf libswscale.so.8.3.100 "${MNT}/opt/ffmpeg-cedar/lib/libswscale.so"
    sudo chroot "${MNT}" /sbin/ldconfig /opt/ffmpeg-cedar/lib 2>/dev/null || true
fi
if [[ -f "${OVERLAY_DIR}/etc/cedarc.conf" ]]; then
    sudo cp -f "${OVERLAY_DIR}/etc/cedarc.conf" "${MNT}/etc/cedarc.conf"
fi

# Copy Kodi advancedsettings.xml & PowerVR/a733-config overlays
if [[ -f "${OVERLAY_DIR}/etc/kodi/advancedsettings.xml" ]]; then
    sudo mkdir -p "${MNT}/etc/skel/.kodi/userdata" "${MNT}/home/${BOARD_USER}/.kodi/userdata" "${MNT}/root/.kodi/userdata"
    sudo cp -f "${OVERLAY_DIR}/etc/kodi/advancedsettings.xml" "${MNT}/etc/skel/.kodi/userdata/"
    sudo cp -f "${OVERLAY_DIR}/etc/kodi/advancedsettings.xml" "${MNT}/home/${BOARD_USER}/.kodi/userdata/"
    sudo cp -f "${OVERLAY_DIR}/etc/kodi/advancedsettings.xml" "${MNT}/root/.kodi/userdata/"
fi

# Seed Kodi Direct-to-Plane DRM_PRIME defaults (plane[96], bypass EGL NV12)
for gdir in "${MNT}/etc/skel/.kodi/userdata" "${MNT}/home/${BOARD_USER}/.kodi/userdata" "${MNT}/root/.kodi/userdata"; do
    sudo mkdir -p "${gdir}"
    if [[ ! -f "${gdir}/guisettings.xml" ]]; then
        sudo tee "${gdir}/guisettings.xml" >/dev/null << "GUI_EOF"
<settings version="2">
    <setting id="videoplayer.useprimedecoder">true</setting>
    <setting id="videoplayer.useprimedecoderforhw" default="true">true</setting>
    <setting id="videoplayer.useprimerenderer">0</setting>
    <setting id="videoplayer.rendermethod" default="true">0</setting>
</settings>
GUI_EOF
    fi
done

# Use board-specific boot.png as Kodi startup splash (e.g. official Banana Pi logo on BPI-M8)
if [[ -n "${BOARD_DIR:-}" && -f "${KERNEL_SRC}/boards/${BOARD_DIR}/boot.png" ]]; then
    sudo mkdir -p "${MNT}/usr/share/kodi/media"
    sudo cp -f "${KERNEL_SRC}/boards/${BOARD_DIR}/boot.png" "${MNT}/usr/share/kodi/media/splash.png"
    sudo cp -f "${KERNEL_SRC}/boards/${BOARD_DIR}/boot.png" "${MNT}/boot/boot.png"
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
After=systemd-user-sessions.service network.target sound.target powervr-load.service plymouth-quit.service
Wants=network-online.target
Conflicts=getty@tty1.service

[Service]
User=${BOARD_USER}
Group=${BOARD_USER}
SupplementaryGroups=video render input audio
Type=simple
WorkingDirectory=/home/${BOARD_USER}
Environment=HOME=/home/${BOARD_USER}
Environment=LD_LIBRARY_PATH=/opt/ffmpeg-cedar/lib
StandardInput=null
StandardOutput=journal
StandardError=journal
ExecStartPre=-/bin/touch /run/bootsplash-stop
ExecStartPre=-/bin/systemctl --no-block stop plymouth-bootsplash.service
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
    ln -sf /dev/null /etc/systemd/system/getty@tty1.service
    systemctl enable kodi.service
"

# Copy latest a733-config if present
if [[ -f "${OVERLAY_DIR}/usr/local/bin/a733-config" ]]; then
    sudo mkdir -p "${MNT}/usr/local/bin"
    sudo cp -f "${OVERLAY_DIR}/usr/local/bin/a733-config" "${MNT}/usr/local/bin/a733-config"
    sudo chmod 0755 "${MNT}/usr/local/bin/a733-config"
fi

echo "[✓] Kodi GUI standalone auto-launch installed & enabled on tty1 (kodi.service)"
