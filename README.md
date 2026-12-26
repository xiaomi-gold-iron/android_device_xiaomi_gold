# Redmi Note 13 5G/13R Pro/POCO X6 Neo 5G (gold/iron) Device Tree

Device tree for RisingOS Revived (Android 17). It is checked out at `device/xiaomi/gold`.

| | |
| --- | --- |
| Releases, what works, tested models | [risingos-gold](https://github.com/xiaomi-gold-iron/risingos-gold#readme) |
| Known issues, what is untested or not done | [GitHub Issues](https://github.com/xiaomi-gold-iron/risingos-gold/issues) |
| How to build | [local_manifests](https://github.com/xiaomi-gold-iron/local_manifests/tree/seventeen#readme) |
| Kernel and modules | Built from [gilt_kernel_xiaomi_gold](https://github.com/xiaomi-gold-iron/gilt_kernel_xiaomi_gold/tree/a16-6.12) via `scripts/build-gilt-kernel.sh` (or prebuilt CI `gilt-6.12-vendor-modules` bundle) at `device/xiaomi/gold-kernel` |
| Proprietary files | [android_vendor_xiaomi_gold](https://github.com/xiaomi-gold-iron/android_vendor_xiaomi_gold/tree/seventeen#readme) |

## Origin

Forked from [Dhterech's tree](https://github.com/Dhterech/android_device_xiaomi_gold) at `6c5bdc8` and maintained on its own since: [our commits](https://github.com/xiaomi-gold-iron/android_device_xiaomi_gold/compare/6c5bdc8...seventeen).

## Scripts

| Script | What it fills |
| --- | --- |
| `scripts/build-gilt-kernel.sh` | Builds `kernel/xiaomi/gold` (`a16-6.12`) from source (2-stage GKI + MTK configs, DTBs, UAPI headers, and stripped `.ko` modules) into `device/xiaomi/gold-kernel` |
| `extract-files.py` | `vendor/xiaomi/gold`, kept as [android_vendor_xiaomi_gold](https://github.com/xiaomi-gold-iron/android_vendor_xiaomi_gold/tree/seventeen#regenerating), from the stock package |
| `patches/apply.sh lineage` | Commits that ROM's platform patches below onto the synced projects; run it after every `repo sync`. A patch that is already in the sources is skipped and named, and one that does not apply stops it |

## Platform patches

`patches/lineage/<project path>/` holds the RisingOS platform patches applied on top of synced projects after `repo sync` via `patches/apply.sh lineage`:

| Area | Summary |
| --- | --- |
| `bionic`, `system/sepolicy` | Shield custom ROM artifacts for untrusted apps while protecting `app_zygote` and hardening `su` transitions |
| `frameworks/base`, `packages/apps/Personalizations` | Cutout progress ring & Dynamic Island positioning/sizing/sync fixes, anti-flicker refresh rate zones, secondary seed theming, and battery/radio stats fixes |
| `packages/apps/Updater` | Separate GAPPS/Vanilla OTA JSON feeds and changelog URL on `xiaomi-gold-iron/risingos-gold` |
| `hardware/mediatek`, `packages/modules/Bluetooth`, `external/setupcompat` | MediaTek 64-bit PowerOffAlarm & boot header fixes, SW codec A2DP fix, and missing partner provider lookup fix |
| `system/core`, `system/fs/fs_mgr` | Allow `kaeru`-patched bootloaders (`fastbootd` lock status and AVB checks) |
| `vendor/lineage`, `vendor/rising`, `vendor/pixel-style`, `vendor/google/apps/SettingsGoogle` | Overlay/addon.d cleanups, avatar picker target fixes, and fastboot script packaging |

## Kernel modules

`modules/` lists which vendor modules go into the vendor ramdisk and `vendor_dlkm`, and which of them load and in what order. They started as stock's (OS3.0.5.0.VNQMIXM); `modules.load.vendor` also loads `wmt_drv.ko`, which the Wi-Fi, Bluetooth, GPS and FM drivers depend on, and no longer names Millet's modules.

## Credits

| Who | For what |
| --- | --- |
| [Dhterech](https://github.com/Dhterech/android_device_xiaomi_gold) | The tree this one was forked from |
| xiaomi-mt6833-dev/device_xiaomi_mt6833-common, aeronruless (Telegram), linastorvaldz (GitHub) | Dhterech's tree is based on their work |
| mt6897-devs/device_xiaomi_duchamp, LineageOS/android_device_xiaomi_rosemary | Dhterech's references |
| claxten10's [mt6833-devs/android_device_xiaomi_gold](https://github.com/mt6833-devs/android_device_xiaomi_gold) | The tree Dhterech's is built on |

Our commits follow other trees in places. Each one says so in its message.

| Followed | In what |
| --- | --- |
| cristidclxvi's [android_device_xiaomi_camellia](https://github.com/cristidclxvi/android_device_xiaomi_camellia) | How double tap to wake is switched, and two Wi-Fi settings |
| LineageOS's [android_device_motorola_mt6768-common](https://github.com/LineageOS/android_device_motorola_mt6768-common) | The stock AIDL audio service, the IMS files, the mtkpower stubs, the GNSS declarations, the power hint for games, and the seven changes for LineageOS 24.0 by Nolen Johnson, Michael Bestas, Nicholas Lim, Elias Gheeraert, Mashopy and Giovanni Ricca |
| LineageOS's android_device_motorola_mt6879-common, android_device_xiaomi_rosemary and android_device_xiaomi_mt6768-common, and crDroid's android_device_xiaomi_everpal | What to take from the stock images and how |
| LineageOS's android_device_motorola_lamu | Building against a prebuilt kernel's headers |
| bengris32 | His patch for Motorola's ImsService, which ours repeats on this device's build of the app |
| Dhterech's [android_kernel_xiaomi_gold](https://github.com/Dhterech/android_kernel_xiaomi_gold) | Loading `wmt_drv.ko` from the vendor module list |

## License

```
#
# SPDX-FileCopyrightText: The LineageOS Project
# SPDX-License-Identifier: Apache-2.0
#
```
