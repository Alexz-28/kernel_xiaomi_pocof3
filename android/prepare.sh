#!/usr/bin/env bash
set -euo pipefail
cd "$1"

# Copies of romiyusnandar's trees (the originals are no longer public), pinned by commit.
fetch() { # path commit
  git init -q "$1"
  git -C "$1" fetch -q --depth 1 https://github.com/Alexz-28/kernel_xiaomi_pocof3 "$2"
  git -C "$1" checkout -q FETCH_HEAD
}
fetch device/xiaomi/alioth_mainline 47042d7f4633e9f96b6b5e51e95b4aa5d43483cf
fetch device/mainline/qcom-common 1f75e6a0a576388bb95552a5c56385d3b8f3e269
fetch kernel/mainline/sm8250-mainline 973ada42a6afc7bb4f9fd0edac50fc8977e39304
dt=device/xiaomi/alioth_mainline

# Dolby has no public source in the tree's dependency list, and audio is not a goal.
sed -i '/audio\/dolby\.mk/d' $dt/device.mk
sed -i '/hardware\/dolby\//d' $dt/BoardConfig.mk

# Only the GPU zap shader is needed from the vendor blobs (syncing the whole repo drags in unrelated modules).
zap=vendor/xiaomi/sm8250-common/proprietary/vendor/firmware/a650_zap.elf
mkdir -p "$(dirname $zap)"
curl -fsSL -o $zap https://raw.githubusercontent.com/TheMuppets/proprietary_vendor_xiaomi_sm8250-common/2d73e05494ac377a596430baec051d6670c5d09b/proprietary/vendor/firmware/a650_zap.elf
head -c4 $zap | grep -q ELF

# Battery safety: refuse to build if the charger limits are not what was reviewed.
k=kernel/mainline/sm8250-mainline
drv=$k/drivers/power/supply/qcom_pm8150b_charger.c
grep -Eq 'define FLOAT_VOLTAGE_MIN_UV[[:space:]]+3600000' $drv
grep -Eq 'define FLOAT_VOLTAGE_STEP_UV[[:space:]]+10000' $drv
grep -q 'voltage-max-design-microvolt = <4450000>;' $k/arch/arm64/boot/dts/qcom/sm8250-xiaomi-alioth.dts
echo "charger limits OK"
