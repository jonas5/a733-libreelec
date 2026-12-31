# a733-libreelec — Unified Allwinner A733 LibreELEC / Kodi Appliance

*(Formerly `orangepi-4pro-libreelec` — expanded across all 4 validated Allwinner A733 `sun60iw2` boards on both **`main` (`6.18.y LTS`)** and **`linux-7.4-wip` (`7.4.y`)**.)*

## Supported Boards (Unified Release Matrix)

| Board | Kernel Branches | Display | Memory / Notes |
|---|---|---|---|
| **[Banana Pi BPI-M8](https://docs.banana-pi.org/en/BPI-M8/BananaPi_BPI-M8)** | `6.18.y LTS` / `7.4.y` | Native HDMI (`1080p@60`, `cma=512M`, `loglevel=3`) | 4 GiB LPDDR5, SDIO `AIC8800D80`, `RTL8211F` GbE |
| **[Orange Pi 4 Pro](http://www.orangepi.org/html/hardWare/computerAndMicrocontrollers/details/Orange-Pi-4-Pro.html)** | `6.18.y LTS` / `7.4.y` | Native HDMI | 12 GiB LPDDR5, M.2 NVMe, SDIO `AIC8800D80`, `YT8531` GbE |
| **[Radxa Cubie A7A](https://radxa.com/products/cubie/a7a/)** | `6.18.y LTS` / `7.4.y` | Native HDMI | 8 GiB LPDDR5, USB `AIC8800D80` |
| **[Radxa Cubie A7S](https://radxa.com/products/cubie/a7s/)** | `6.18.y LTS` / `7.4.y` | **USB-C DisplayPort Alt Mode** | 4 GiB LPDDR5, USB `AIC8800D80` |

## Architecture & Zero-Copy Notes

- **Kernel & U-Boot Sync**: `.github/workflows/libreelec-all-boards.yml` pulls the latest board patches, device trees, `u-boot-mainline-framebuffer`, and kernel configs directly from [`jonas5/Allwinner-A733-kernel`](https://github.com/jonas5/Allwinner-A733-kernel) (`main` or `linux-7.4-wip`).
- **Hardware Video Engine**: Live `sun60iw2` kernels expose Allwinner **Cedar (`/dev/cedar_dev`, `/dev/cedar_dev_ve2`)**. Mainline `sunxi-cedrus` (`/dev/media0` V4L2-Request) is not yet enabled on `sun60iw2`; `patch/0002-libreelec-kodi-cedrus-v4l2.patch` holds the atomic 4K DRM modifier hook (`allow_fb_modifiers = true`).
- **APT Kernel Protection**: Includes `/etc/apt/preferences.d/99-no-debian-kernel.pref` so upstream Debian kernels cannot overwrite `/boot/uInitrd`. Always install `wireguard-tools` (not the `wireguard` metapackage).
- **Cooling Requirement**: Fit a **heatsink + small active fan** for sustained 2K/4K playback (live BPI-M8 testing showed `87°C` / `-286 MHz` throttling bare vs. **`61–66°C` / full `1.794 + 2.002 GHz`** with a 1-inch airflow fan).

## Verified Playback Benchmarks (Banana Pi BPI-M8, Linux `7.4.0-sun60iw2`)

Measured live on a **Banana Pi BPI-M8** (4 GiB LPDDR5, heatsink + small fan, `1920×1080@60` HDMI monitor, Kodi 21.2 GBM Direct-to-Plane on `sunxi-drm`):

| Resolution / Codec | Decode Path | Measured FPS / Speed | CPU / GPU Usage | Memory | Temps | Notes |
|---|---|---|---|---|---|---|
| **1080p60 H.264** (`4 Mbps`) | Hardware VPU zero-copy (`DRM_PRIME` `NV12` → `plane[96]`) | **123 FPS** (`2.05×` realtime) | ~15% CPU · GPU GUI idle ~11% | `~3.4 GB` avail | **36–38 °C** | Rock-solid, zero drops |
| **4K30 H.264** (`1–8 Mbps`) | Hardware VPU zero-copy (`DRM_PRIME` `NV12`) | **29.5 FPS** (`0.98×` realtime) | ~20–25% CPU · PowerVR BXM-4-64 GUI | `~2.9 GB` avail | **37–41 °C** | At `ve-dec = 624 MHz` (~255 Mpix/s ceiling) |
| **4K30 H.264** (`11–16 Mbps` peaks) | Auto-bypass → 8-core NEON CPU (`YU12` → `plane[96]`, HW scale to 1080p) | **31.8 FPS** (`1.06×` realtime) | **`218%`** (~2.2 / 8 cores) · GPU GUI | `382 MB` RSS (`2.30 GB` avail) | **49.2–53.7 °C** | Smooth past `00:45`, zero stalls/flicker |
| **4K60 H.264** (`8 Mbps`) | H.264 HW (`30.5 FPS`, `0.51×`) / CPU (`34.8 FPS`, `0.58×`) | **30.5–34.8 FPS** | Exceeds real-time H.264 budget | — | — | H.264 spec limit on A733; 4K60 requires HEVC |

### Display, Memory & OSD Notes
- **Dual-Plane Dirty-Region Tuning**: `overlay/etc/kodi/advancedsettings.xml` sets `algorithmdirtyregions=3`, `nofliptimeout=0`, and `smartredraw=true` so idle video playback avoids redundant GUI plane atomic commits on `sunxi-drm` (eliminating flicker during playback).
- **Kodi `O` Overlay FPS Readout**: When using Direct-to-Plane video rendering (`plane[96]` `vch0`), Kodi's `O` (Player Process Info) overlay reports the **GUI/composite loop rate** rather than the hardware video plane flip rate, so the HUD readout appears lower than actual smooth on-screen video playback.
- **GPU GUI (`PowerVR BXM-4-64`)**: Direct-to-Plane (`useprimerenderer=0`) is required; EGL `NV12` DMA-BUF import is not currently supported on open Zink (`EGL_BAD_ALLOC` `0x3003`).
- **Memory**: `4 GiB` RAM is sufficient (`2.3–3.5 GiB` available during playback). Video buffers allocate from `/dev/dma_heap/system` (normal RAM), not CMA.

## Building (GitHub Actions)

1. Open **Actions → Build A733 LibreELEC (All Boards)**.
2. Choose `board` (`all` or a single board), `channel` (`omega` / `piers`), and `kernel_ref` (`main` for `6.18.y LTS` or `linux-7.4-wip` for `7.4.y`).
3. All selected boards publish to a single unified GitHub Release (`a733-libreelec-<channel>-<kernel_ref>`).

## Support, Commercial & Independent Project Notice

> **Independent Project Notice:** `raccoon.ing` and **a733-libreelec** are maintained by an independent individual developer and are **not affiliated with, endorsed by, or sponsored by Allwinner Technology Co., Ltd.** or any listed SBC manufacturer (Radxa, Orange Pi/Xunlong, Banana Pi, ArmSoM). All product names, logos, and trademarks are the property of their respective owners.

For commercial OEM/ODM BSP engineering (note: product certification remains the sole responsibility of the manufacturer/integrator): **[commercial.raccoon.ing](https://commercial.raccoon.ing/#contact)** · `support@raccoon.ing`.
