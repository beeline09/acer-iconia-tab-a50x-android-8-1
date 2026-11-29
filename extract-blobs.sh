#!/bin/bash
# Извлечение проприетарных файлов picasso (NVIDIA, Broadcom, Acer, AKM) с планшета
# в <корень-AOSP>/vendor/acer/picasso/proprietary/ — один раз, перед сборкой.
#
# Нужен планшет с уже установленной прошивкой (7.1.2 или 8.1; root не требуется) и adb.
# Список файлов хранится только в make-файлах вендора: tools/blobs.py выводит его
# оттуда и проверяет, что после извлечения всё на месте.
#
# Запуск:  ./extract-blobs.sh <корень-AOSP> [serial-adb]
# Пример:  ./extract-blobs.sh ~/aosp 0123456789ABCDEF
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
AOSP="${1:?Укажите корень AOSP: ./extract-blobs.sh ~/aosp}"
exec python3 "$SCRIPT_DIR/tools/blobs.py" extract --aosp "$AOSP" --repo "$SCRIPT_DIR" ${2:+--serial "$2"}
