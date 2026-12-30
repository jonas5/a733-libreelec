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

## Building (GitHub Actions)

1. Open **Actions → Build A733 LibreELEC (All Boards)**.
2. Choose `board` (`all` or a single board), `channel` (`omega` / `piers`), and `kernel_ref` (`main` for `6.18.y LTS` or `linux-7.4-wip` for `7.4.y`).
3. All selected boards publish to a single unified GitHub Release (`a733-libreelec-<channel>-<kernel_ref>`).

## Support, Commercial & Independent Project Notice

> **Independent Project Notice:** `raccoon.ing` and **a733-libreelec** are maintained by an independent individual developer and are **not affiliated with, endorsed by, or sponsored by Allwinner Technology Co., Ltd.** or any listed SBC manufacturer (Radxa, Orange Pi/Xunlong, Banana Pi, ArmSoM). All product names, logos, and trademarks are the property of their respective owners.

For commercial OEM/ODM BSP engineering (note: product certification remains the sole responsibility of the manufacturer/integrator): **[commercial.raccoon.ing](https://commercial.raccoon.ing/#contact)** · `support@raccoon.ing`.
