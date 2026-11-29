#!/bin/bash
# ПОЛНЫЙ конвейер 8.1: ядро -> setup -> система -> CWM zip
# Запуск: ./build-all-81.sh <корень-AOSP> [выходной-zip]
# Нужны: JDK 8 (JAVA_HOME, ~/jdk8-old или системный openjdk-8), python3, git, ccache (необязательно)
set -o pipefail
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
exec > >(tee "$SCRIPT_DIR/build-all-81.log") 2>&1
AOSP="${1:?Укажите корень AOSP, например: ./build-all-81.sh ~/aosp}"
OUTZIP="${2:-$SCRIPT_DIR/picasso-81-a50x-full.zip}"

echo "=== [$(date '+%F %T')] BUILD-ALL-81: AOSP=$AOSP ==="
[ -d "$AOSP/build/make" ] || { echo "FATAL: $AOSP — не корень AOSP 8.1 (нет build/make)"; exit 1; }

# JDK 8 обязателен
if [ -z "$JAVA_HOME" ]; then
  for d in "$HOME/jdk8-old" /usr/lib/jvm/java-8-openjdk-amd64 /usr/lib/jvm/java-8-openjdk; do
    [ -x "$d/bin/javac" ] && { export JAVA_HOME="$d"; break; }
  done
fi
if [ -z "$JAVA_HOME" ] || [ ! -x "$JAVA_HOME/bin/javac" ]; then
  echo "FATAL: не найден JDK 8 — задайте JAVA_HOME (см. README)"; exit 1
fi
if ! "$JAVA_HOME/bin/javac" -version 2>&1 | grep -q '^javac 1\.8\.'; then
  echo "FATAL: JAVA_HOME=$JAVA_HOME — это не JDK 8 ($("$JAVA_HOME/bin/javac" -version 2>&1))"; exit 1
fi
echo "JDK: $JAVA_HOME ($("$JAVA_HOME/bin/javac" -version 2>&1))"

# ---------- ЭТАП 0: хост-окружение ----------
echo "--- [0/5] Хост: python-обёртки, lib32z1, настройки Jack"
# Предсобранный python2.7.5 из AOSP — 32-битный и без модуля zlib: он заменяется обёрткой
# над системным python2.7.
PB="$AOSP/prebuilts/python/linux-x86/2.7.5/bin"
if [ -f "$PB/python2.7" ] && ! grep -q "usr/bin/python2.7" "$PB/python2.7" 2>/dev/null; then
  mv "$PB/python2.7" "$PB/python2.7.real32"
  printf '#!/bin/bash\nexec /usr/bin/python2.7 "$@"\n' > "$PB/python2.7"; chmod +x "$PB/python2.7"
  echo "  python: обёртка на системный python2.7 установлена"
fi
dpkg -s lib32z1 >/dev/null 2>&1 || echo "  ВНИМАНИЕ: не установлен пакет lib32z1 (sudo apt install lib32z1) — часть хост-инструментов 32-битные"
# Jack: сертификат сервера выписан на localhost — клиент должен обращаться по этому имени
if [ -f "$HOME/.jack-settings" ]; then
  sed -i 's/^SERVER_HOST=.*/SERVER_HOST=localhost/' "$HOME/.jack-settings"
  find "$HOME/.jack-server" -type d -exec chmod 700 {} \; 2>/dev/null
  find "$HOME/.jack-server" -type f -exec chmod 600 {} \; 2>/dev/null
fi

# ---------- ЭТАП 1: ядро ----------
echo "--- [1/5] Ядро (arm-eabi-4.8 из prebuilts)"
export PATH="$AOSP/prebuilts/gcc/linux-x86/arm/arm-eabi-4.8/bin:$PATH"
export KBUILD_BUILD_USER=beeline09 KBUILD_BUILD_HOST=picasso
export SOURCE_DATE_EPOCH=1794506790
(
  cd "$SCRIPT_DIR/kernel/acer/picasso" || exit 1
  ./build.sh || { echo FATAL_KERNEL; exit 1; }
) || { echo FATAL_KERNEL; exit 1; }
cp "$SCRIPT_DIR/kernel/acer/picasso/zImage-final" "$SCRIPT_DIR/device/acer/picasso/kernel" || { echo FATAL_KERNEL_COPY; exit 1; }
ls -la "$SCRIPT_DIR/device/acer/picasso/kernel"
md5sum "$SCRIPT_DIR/device/acer/picasso/kernel"

# ---------- ЭТАП 2: setup ----------
echo "--- [2/5] Setup дерева AOSP"
(cd "$AOSP" && bash "$SCRIPT_DIR/setup-81.sh") || { echo FATAL_SETUP; exit 1; }

# ---------- ЭТАП 3: система ----------
echo "--- [3/5] AOSP make (jdk8 + ccache)"
export PATH="$JAVA_HOME/bin:$AOSP/prebuilts/python/linux-x86/2.7.5/bin:$PATH"
export USE_CCACHE=1 CCACHE_DIR="${CCACHE_DIR:-$HOME/ccache}"
(
  cd "$AOSP" || exit 1
  mkdir -p out/target/product/picasso
  cp -f device/acer/picasso/kernel out/target/product/picasso/kernel 2>/dev/null || true
  source build/envsetup.sh || exit 1
  lunch picasso-userdebug || exit 1
  make -j"$(nproc)" || exit 1
) || { echo FATAL_MAKE; exit 1; }
[ -f "$AOSP/out/target/product/picasso/system.img" ] || { echo FATAL_NO_SYSTEMIMG; exit 1; }
[ -f "$AOSP/out/target/product/picasso/boot.img" ] || { echo FATAL_NO_BOOTIMG; exit 1; }

# Корневые сертификаты: сборщик AOSP восстанавливает свой набор из conscrypt — возвращается
# набор устройства
cp -f "$SCRIPT_DIR/device/acer/picasso/cacerts/"* \
      "$AOSP/out/target/product/picasso/system/etc/security/cacerts/" 2>/dev/null || true
echo "  корневые сертификаты: $(ls "$AOSP/out/target/product/picasso/system/etc/security/cacerts" | wc -l)"

# ---------- ЭТАП 4: CWM zip ----------
echo "--- [4/5] CWM update-zip (python-zipfile, flags 0x0, update-binary)"
# boot.img собирается AOSP из подложенного ядра (этап 3)
python3 "$SCRIPT_DIR/tools/make-full-zip.py" "$AOSP" "$OUTZIP" \
  || { echo FATAL_ZIP; exit 1; }

echo "=== [$(date '+%F %T')] BUILD-ALL-81 COMPLETE: $OUTZIP ==="
