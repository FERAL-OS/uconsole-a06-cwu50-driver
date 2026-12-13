# uConsole A06: New CWU50 Panel Driver (out-of-tree module)

A drop-in replacement `panel-cwu50` kernel module for the ClockworkPi uConsole with the A06 core (RK3399), for units that ship with the **newer CWU50 display panel**. On the stock Armbian image the old panel driver runs the wrong init sequence for this panel, so the screen stays blank or shows garbage.

Tested on one unit only: A06 core, V5 mainboard, new CWU50 panel, Armbian 22.05.3, kernel `5.15.119-rockchip64`, booting from microSD. Other kernels, images and panel revisions are untested. If it works (or does not) on yours, please open an issue.

## Credits

* The new-panel init sequence, panel detection logic and the driver this is based on come from **Rex** (`rex <rex@linux.com>`), commit `5633aedcb3fd632d64c54db0184880d1954de62b` "ClockworkPi Drivers" (3 Feb 2026) in the `raspberrypi/linux` tree. That is the Raspberry Pi CM-series driver; this repo only ports it to the A06's 5.15 kernel and RK3399 display timings.
* The older-panel driver for the A06 that this was compared against came from an earlier community patch (`saeziae`). I do not have a full name or link for the original author, so if you know it, please tell me and I will credit it properly.
* The JD9365DA-H3 controller register notes are from the vendor's preliminary user guide (`JD9365DA-H3_User_Guide_Preliminary_V0.00`), shipped in ClockworkPi's uConsole repository.
* Banding investigation, 5.15 port, tunable parameters and the build script: Z.A Whyman.

## What changed from Rex's driver

* Backported to 5.15: no `prepare_prev_first`, and `mipi_dsi_driver.remove` returns `int`.
* Forces the new-panel path by default (`new_panel=1`). Rex's autodetect reads a reset GPIO and a DCS register, which on the A06 reported the new panel correctly (`39 00 00`), but forcing it removes a failure point. Set `new_panel=-1` to use autodetect.
* RK3399 VOP timing: 61538 kHz pixel clock, htotal 787 (the VOP then reads back 61538462 Hz).
* Runtime tuning parameters (below), mainly to remove faint vertical banding.

## Module parameters

| Parameter | Default | Meaning |
|---|---|---|
| `new_panel` | 1 | -1 autodetect, 0 old panel, 1 new panel |
| `clock_khz` | 61538 | Pixel clock |
| `hfp`, `hsw`, `htotal` | 30, 15, 787 | Horizontal timing |
| `vfp`, `vsw`, `vbp` | 8, 2, 16 | Vertical timing |
| `video_mode` | 0 | DSI mode: 0 burst+pulse, 1 pulse, 2 burst+events |
| `jdt` | -1 | Source inversion type (reg 0x38). -1 keeps stock (column) |
| `vcom_delta` | 0 | Offset to both VCOM registers, clamped to +-20 (10 mV steps) |
| `test_pattern` | -1 | Panel's built-in test pattern 0 to 15, -1 off |

The tuning parameters (`jdt`, `vcom_delta`, `test_pattern`) are writable at runtime under `/sys/module/panel_cwu50/parameters/`. The rest (timing, `video_mode`, `new_panel`) are read-only after load, so set them with a `modprobe.d` options line and reboot.

Copy `tune.sh` and `color.py` to the uConsole to use them.

`tune.sh <parameter> <value>` changes one of the writable parameters and re-runs the panel init. Run it on the uConsole, from a terminal inside the desktop session (or over SSH, since it sets `DISPLAY=:0`), and it needs `sudo`. Be aware that it also switches the panel on with `--rotate right --primary` and turns `HDMI-1` off.

## Build (cross-compile on a PC or WSL)

You need the device's kernel config, because the module has to match the running kernel's `vermagic`.

1. Copy the config from the device: `scp cpi@<device>:/boot/config-5.15.119-rockchip64 .`
2. Put it next to `build.sh`, then run `./build.sh`. It needs a Debian or Ubuntu machine (WSL is fine) with `sudo`, because it installs the cross-compiler and build packages with `apt-get`. It downloads vanilla Linux 5.15.119 (a large download), applies that config, prepares the tree and builds `panel-cwu50.ko`.
3. Check `modinfo panel-cwu50.ko | grep vermagic`. It must read `5.15.119-rockchip64 SMP preempt mod_unload aarch64`.

Expect unresolved-symbol warnings at the end (there is no `Module.symvers`). They are harmless here because the kernel has `CONFIG_MODVERSIONS` off. The script builds the host tools with `-std=gnu11`, which newer host GCC versions (such as GCC 15) need for kernel 5.15.

## Install on the device

Back up the stock module first, then replace it:

```
sudo cp /lib/modules/5.15.119-rockchip64/kernel/drivers/gpu/drm/panel/panel-cwu50.ko.xz ~/panel-cwu50.ko.xz.orig
sudo rm /lib/modules/5.15.119-rockchip64/kernel/drivers/gpu/drm/panel/panel-cwu50.ko.xz
sudo cp panel-cwu50.ko /lib/modules/5.15.119-rockchip64/kernel/drivers/gpu/drm/panel/
sudo depmod -a
```

Then reboot. The module is not in the initramfs, so it loads once the root filesystem is up. The kernel will report itself as tainted, because the module is unsigned (`CONFIG_MODULE_SIG=y` but not enforced).

Confirm in `dmesg | grep -i cwu50`. You should see a `timing:` line and a `tuning:` line, for example `tuning: jdt=-1 vcom_delta=0 test_pattern=-1`.

## Fixing faint vertical banding (VCOM tuning)

On the new panel, smooth dark greys can show faint vertical bands. They are present in the panel's own built-in gradient test patterns, so they come from the panel itself, not from DSI timing, video mode or inversion. They went away with a small VCOM offset.

1. Show a dark grey full-screen colour for a few seconds with `color.py` (needs `sudo apt install python3-tk`): `DISPLAY=:0 python3 color.py '#404040' 5`. Darker greys (about #404040) showed it most clearly for me. Black and white did not.
2. Try offsets live: `./tune.sh vcom_delta -6`, then `-9`, `-11`, `-12`, and so on, and re-run the colour test each time.
3. Look for the value where the banding is least visible. Too far either way adds slight flicker, so also watch for that.
4. Make it permanent (see below).

### Does the value survive a reboot?

Not if you only set it live. `tune.sh` and writes to `/sys/module/panel_cwu50/parameters/` are lost on reboot. To keep a value:

* Module (the 5.15 build above): `echo "options panel-cwu50 vcom_delta=-11" | sudo tee /etc/modprobe.d/cwu50.conf`
* Built into the kernel: `modprobe.d` has no effect. Add `panel_cwu50.vcom_delta=-11` to the kernel command line.
* feral OS: -11 is already the default. For a different value, add `panel_cwu50.vcom_delta=N` to the `bootargs` line in `board/uconsole-a06/boot.cmd`, rebuild, and flash the new image. `update` does not replace the boot script.

Use your own value in place of -11.


On my unit the best range was about -9 to -12 and I settled on **-11**. That value is for my unit only, and the optimum is probably per panel, so find your own. The remaining banding after tuning is faint enough that I cannot tell it from imagination. That is a by-eye result, not a measurement.

## Known issues and things I have not worked out

* Boot console orientation: on the built-in panel the console is upright when HDMI is not forced as the primary display. While `video=HDMI-A-1:...` was set, the panel console was sideways instead (the panel is natively portrait, 720x1280). With an HDMI monitor attached, I see the console sideways on HDMI until the desktop starts. I have not tested why, and I have not tried `fbcon=rotate`.
* The backlight has occasionally dropped to 1 of 9 on its own. Cause unknown. Set it with `echo 5 | sudo tee /sys/class/backlight/backlight@0/brightness`.
* Desktop layout: if you force HDMI with `video=HDMI-A-1:...` in `armbianEnv.txt`, HDMI becomes the primary display and the panel becomes a second screen. Remove that argument for a normal handheld setup, and set rotation with `xrandr --output DSI-1 --auto --rotate right --primary` (an XFCE autostart entry makes it stick).

## Kernel 6.6 (patch)

`patches/linux-6.6/0001-drm-panel-add-cwu50.patch` adds this driver to a mainline 6.6 kernel tree (written against 6.6.163). It adds the source file plus the `DRM_PANEL_CWU50` Kconfig and Makefile entries. Apply it from the top of the kernel tree with `patch -p1`.

The patch is only the panel driver. You also need an OCP8178 backlight driver and a device tree for the uConsole A06. The set used by [feral OS](https://github.com/FERAL-OS/FERAL-OS) is in `board/uconsole-a06/patches/linux/`.

Status: shows a picture on my unit, with the driver built into the feral OS kernel. VCOM banding has not been checked on 6.6.

The default `vcom_delta` here is 0, as above. feral OS ships -11, which is tuned to my panel. If the driver is built in, set it on the kernel command line with `panel_cwu50.vcom_delta=-11` (use your own value).

## Licence

GPL v2, matching the kernel code this derives from. See `LICENSE`.
