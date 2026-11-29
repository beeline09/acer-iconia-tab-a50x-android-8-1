#!/bin/bash
# Сборка ядра picasso для Acer Iconia Tab A500/A501 (Tegra 2) под Android 8.1
# Перед запуском: export PATH=<arm-eabi-4.8>/bin:$PATH
set -e
echo "=== picasso kernel build (Android 8.1) ==="

# Постоянные метаданные сборки: повторные сборки одного исходника идентичны
export KBUILD_BUILD_USER="${KBUILD_BUILD_USER:-beeline09}"
export KBUILD_BUILD_HOST="${KBUILD_BUILD_HOST:-picasso}"
export SOURCE_DATE_EPOCH="${SOURCE_DATE_EPOCH:-1794506790}"

# Хост-инструменты входят в репозиторий в собранном виде (их исходники не собираются GCC 10+)
chmod +x scripts/dtc/dtc scripts/mod/modpost scripts/basic/fixdep \
  scripts/sortextable scripts/selinux/genheaders/genheaders \
  scripts/selinux/mdp/mdp scripts/conmakehash scripts/kallsyms
find scripts \( -name "*.o" -o -name "*.tab.h" -o -name "*.tab.c" -o -name "*.lex.c" \) \
  -exec touch {} \; 2>/dev/null

# Конфигурация
make ARCH=arm picasso_a501_81_defconfig
make ARCH=arm olddefconfig

# Параметры, без которых Android 8.1 на этом устройстве не запускается
for opt in 'CONFIG_ANDROID_BINDER_DEVICES="binder,hwbinder,vndbinder"' 'CONFIG_USB_FUNCTIONFS=y' \
           'CONFIG_FRAMEBUFFER_CONSOLE=y' 'CONFIG_FRAMEBUFFER_CONSOLE_DETECT_PRIMARY=y'; do
  grep -q -F "$opt" .config || { echo "FATAL: в конфигурации нет $opt"; exit 1; }
done
grep -q -F 'CONFIG_CMDLINE="androidboot.selinux=permissive androidboot.hardware=picasso panic=10 console=tty0 loglevel=7 audit=0"' .config \
  || { echo "FATAL: CONFIG_CMDLINE не та"; exit 1; }
grep -E '^CONFIG_(ANDROID_BINDER_DEVICES|USB_FUNCTIONFS|FRAMEBUFFER_CONSOLE=|CMDLINE)=' .config

# Сборка
make ARCH=arm CROSS_COMPILE=arm-eabi- -j$(nproc) zImage dtbs

# Склейка DTB (обязательно)
cat arch/arm/boot/zImage arch/arm/boot/dts/tegra20-picasso.dtb > zImage-final
SZ=$(stat -c%s zImage-final)
echo ""
echo "zImage+DTB: $SZ bytes (limit 4032056)"
if [ $SZ -lt 4032056 ]; then
  echo "OK — use zImage-final"
  md5sum zImage-final
else
  echo "TOO BIG!"
  exit 1
fi
