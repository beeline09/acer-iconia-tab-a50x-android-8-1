#!/bin/bash
# Подготовка дерева AOSP android-8.1.0_r81 для picasso (A500/A501) — Android 8.1
# Запускать ИЗ КОРНЯ ДЕРЕВА AOSP:  /path/to/repo-81/setup-81.sh
set -e
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
AOSP_ROOT="$(pwd)"

echo "=== picasso 8.1 setup: AOSP=$AOSP_ROOT, repo=$SCRIPT_DIR ==="
[ -d "$AOSP_ROOT/build/make" ] || { echo "FATAL: запустите из корня AOSP 8.1 (build/make)"; exit 1; }

# 1. Ядро: предсобранный файл (собирается отдельно, tools/build-kernel.sh; внутри дерева AOSP ядро
#    не собирается). Файл подкладывается в device/, откуда его берёт TARGET_PREBUILT_KERNEL.
if [ -f "$SCRIPT_DIR/kernel/acer/picasso/zImage-final" ]; then
  cp "$SCRIPT_DIR/kernel/acer/picasso/zImage-final" "$SCRIPT_DIR/device/acer/picasso/kernel"
  echo "  ядро: zImage-final подложен ($(md5sum < "$SCRIPT_DIR/kernel/acer/picasso/zImage-final" | cut -c1-32), $(stat -c %s "$SCRIPT_DIR/kernel/acer/picasso/zImage-final") Б)"
else
  echo "FATAL: нет kernel/acer/picasso/zImage-final — соберите ядро: ./build-all-81.sh <корень AOSP>"
  exit 1
fi

# 2. hardware: драйверы Broadcom (bcmdhd, libbt) — из репозитория; hardware/libhardware_legacy
#    остаётся из манифеста AOSP без изменений
mkdir -p hardware
rm -rf hardware/broadcom
cp -a "$SCRIPT_DIR/hardware/broadcom" hardware/

# 3. Device trees
mkdir -p device/acer device/samsung vendor/acer
rm -rf device/acer/picasso device/samsung/p4-common
cp -a "$SCRIPT_DIR/device/acer/picasso" device/acer/
cp -a "$SCRIPT_DIR/device/samsung/p4-common" device/samsung/

# 4. Патчи платформы: по одному на проект (имя = путь проекта, «/» заменён на «__»), полный
#    git-binary diff «чистый android-8.1.0_r81 -> рабочее дерево». Применяются в корне дерева;
#    уже применённый патч пропускается.
shopt -s nullglob
PATCHES=("$SCRIPT_DIR"/patches/*.patch)
patch_err="$(mktemp)"
applied=0
for patchfile in "${PATCHES[@]}"; do
  if (cd "$AOSP_ROOT" && git apply --binary --whitespace=nowarn --reverse --check "$patchfile" 2>/dev/null); then
    continue
  fi
  if ! (cd "$AOSP_ROOT" && git apply --binary --whitespace=nowarn --check "$patchfile" 2>"$patch_err"); then
    echo "FATAL: $(basename "$patchfile") не применился (нужно чистое дерево android-8.1.0_r81):"
    head -5 "$patch_err"
    rm -f "$patch_err"
    exit 1
  fi
  (cd "$AOSP_ROOT" && git apply --binary --whitespace=nowarn "$patchfile")
  applied=$((applied+1))
done
rm -f "$patch_err"
echo "  патчи: применено $applied, пропущено (уже стояли) $((${#PATCHES[@]} - applied))"

# external/chromium-webview конфликтует с vendor-версией — убрать
[ -d external/chromium-webview ] && rm -rf external/chromium-webview && echo "  chromium-webview: удалён"

# 5. Браузер (в манифесте AOSP 8.1 его нет) — из репозитория
mkdir -p packages/apps
rm -rf packages/apps/Browser
cp -a "$SCRIPT_DIR/packages/apps/Browser" packages/apps/

# 6. vendor: открытые компоненты + make-файлы вендора Acer + проверка проприетарных файлов
rm -rf vendor/decatf
cp -a "$SCRIPT_DIR/vendor/decatf" vendor/
echo "  vendor/decatf: разложен"
# В репозитории хранятся только make-файлы вендора Acer. Сами проприетарные файлы лежат в
# vendor/acer/picasso/proprietary/ дерева AOSP — их извлекает extract-blobs.sh <корень AOSP>
# с планшета, где уже установлена эта прошивка. Список файлов выводит tools/blobs.py из make-файлов.
mkdir -p vendor/acer/picasso/proprietary
cp -f "$SCRIPT_DIR/vendor/acer/picasso/picasso-vendor.mk" vendor/acer/picasso/
cp -f "$SCRIPT_DIR/vendor/acer/picasso/proprietary/Android.mk" vendor/acer/picasso/proprietary/
if ! python3 "$SCRIPT_DIR/tools/blobs.py" check --aosp "$AOSP_ROOT" --repo "$SCRIPT_DIR"; then
  echo "  FATAL: не хватает проприетарных файлов — без них прошивка не заработает."
  echo "         Подключите планшет с установленной прошивкой и выполните:"
  echo "         $SCRIPT_DIR/extract-blobs.sh $AOSP_ROOT"
  exit 1
fi

# 7. Проверка
ok=1
[ -f device/acer/picasso/AndroidProducts.mk ] && echo "AndroidProducts.mk OK" || ok=0
[ -f device/samsung/p4-common/p4-common.mk ] && echo "p4-common.mk OK" || ok=0
grep -q TARGET_PREBUILT_KERNEL device/acer/picasso/BoardConfig.mk && echo "PREBUILT_KERNEL OK" || ok=0
[ -f device/acer/picasso/kernel ] && echo "ядро OK" || ok=0
[ -d hardware/broadcom/wlan ] && echo "broadcom OK" || ok=0
[ -f vendor/acer/picasso/picasso-vendor.mk ] && echo "picasso-vendor.mk OK" || ok=0
grep -q 'android.hardware.audio@2.0-service' device/acer/picasso/device.mk && echo "HIDL-обёртки OK" || ok=0
[ $ok = 1 ] && echo "=== SETUP-81 OK ===" || { echo "SETUP_FAILED"; exit 1; }
