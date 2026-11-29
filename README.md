# Android 8.1 Oreo для Acer Iconia Tab A500/A501

Экспериментальный порт Android 8.1.0 (AOSP `android-8.1.0_r81`) на Acer Iconia Tab A500/A501
(кодовое имя **picasso**: NVIDIA Tegra 2 T250, два Cortex-A9, 1 ГБ ОЗУ, без NEON).

Для повседневного использования предназначен [порт Android 7.1.2](https://github.com/beeline09/acer-iconia-tab-a50x-android-7-1-2):
в нём работают Wi-Fi, камеры, GPS и датчики. Этот репозиторий — текущее состояние работы над 8.1.

## Состояние

Подтверждено на устройстве (A501, загрузка со второго загрузочного раздела):

- загрузка до рабочего стола (Launcher, SystemUI), `sys.boot_completed`;
- экран и графика: SurfaceFlinger через HWC1, GLES на проприетарных библиотеках NVIDIA;
- подсветка и регулировка яркости;
- USB-отладка (adb);
- запуск аудиослужбы и службы графического буфера.

Не работает:

| Подведомственность | Состояние |
|---|---|
| Wi-Fi | нет HIDL-обёртки над драйвером bcmdhd (осталась заглушка `setMode`) |
| Bluetooth | стек перезапускается: не перенесён обход мусорных байтов BCM4329 |
| Датчики (акселерометр, гироскоп, компас, освещённость) | HAL Acer аварийно завершается в службе 8.1; автоповорот и автояркость не работают |
| GPS | не подключён |
| Камеры | HAL отключён |
| Аппаратное декодирование видео | нет |

Не проверялось: вывод звука на динамик, микрофон, вибромотор. Корневые сертификаты — набор
AOSP `r81` (2017 год): часть современных HTTPS-сайтов не откроется.

Особенности:

- SELinux в режиме permissive (задано в командной строке ядра);
- при загрузке на экран выводится журнал ядра (до запуска SurfaceFlinger);
- первый запуск после очистки кеша занимает 5–10 минут (компиляция приложений), повторный — около
  полутора минут; после пяти неудачных загрузок среда исполнения очищает кеш и компиляция повторяется.

## Состав репозитория

| Путь | Описание |
|---|---|
| `kernel/acer/picasso/` | Исходники ядра Linux 3.8.13 и `build.sh` (конфигурация `picasso_a501_81_defconfig`) |
| `device/acer/picasso/` | Device tree (AndroidProducts, BoardConfig, fstab, конфигурация HIDL-обёрток) |
| `device/samsung/p4-common/` | Общий device tree (sepolicy, шимы, аудио, графический стек NVIDIA) |
| `patches/` | Патчи платформы: по одному на проект, полный diff от чистого `android-8.1.0_r81` |
| `packages/apps/Browser/` | Браузер (адаптирован к 8.1) |
| `vendor/decatf/` | Открытые компоненты: WebView, Launcher3, busybox, addon.d |
| `hardware/broadcom/` | Драйверы Wi-Fi и Bluetooth Broadcom (bcmdhd) |
| `vendor/acer/picasso/` | Make-файлы проприетарных модулей Acer/NVIDIA |
| `tools/` | `blobs.py` (список и извлечение проприетарных файлов), `make-full-zip.py`, `update-binary`, `fixperms` |
| `setup-81.sh` | Подготовка дерева AOSP: патчи, device/vendor, проверка проприетарных файлов |
| `build-all-81.sh` | Полный конвейер: ядро → подготовка → система → CWM zip |
| `extract-blobs.sh` | Извлечение проприетарных файлов с планшета |
| `DECISIONS.md` | Технические решения: назначение каждого патча |

## Сборка

### Требования

- Ubuntu 18.04–22.04 (проверено на Ubuntu 22.04 под WSL2), около 250 ГБ на диске, 16 ГБ ОЗУ;
- JDK 8 (например, распакованный в `~/jdk8-old`, или пакет `openjdk-8-jdk`);
- пакеты, перечисленные в [требованиях AOSP к сборке](https://source.android.com/setup/build/requirements);
  дополнительно нужны `lib32z1`, `git`, `repo`, `python3`, `ccache` (необязательно).

### Шаги

```bash
# 1. Исходники AOSP
mkdir -p ~/aosp && cd ~/aosp
repo init -u https://android.googlesource.com/platform/manifest -b android-8.1.0_r81
repo sync -j4 --no-clone-bundle

# 2. Этот репозиторий
git clone https://github.com/beeline09/acer-iconia-tab-a50x-android-8-1.git
cd acer-iconia-tab-a50x-android-8-1

# 3. Проприетарные файлы — с планшета, где уже установлена прошивка 7.1.2 или 8.1
./extract-blobs.sh ~/aosp            # второй аргумент — серийный номер adb, если устройств несколько

# 4. Сборка: ядро, система, обновочный zip
./build-all-81.sh ~/aosp             # результат: picasso-81-a50x-full.zip
```

Журнал сборки — `build-all-81.log` в каталоге репозитория.

Порядок шагов 1 и 2 можно поменять. Синхронизацию AOSP нужно запускать с небольшим числом
потоков (`-j4`): при большем Google отвечает ошибкой 429.

### Проприетарные файлы

Проприетарные библиотеки NVIDIA, Broadcom и Acer в репозиторий не входят. Их 82; список выводится
из make-файлов (`tools/blobs.py`), `extract-blobs.sh` скачивает их с планшета через adb (root не
нужен) в `~/aosp/vendor/acer/picasso/proprietary/`. Без обязательных файлов `setup-81.sh`
останавливается с перечнем недостающего. Файл считается необязательным, если в make-файле он стоит
внутри условия вида `ifneq (,$(wildcard …))`; так оформлены HAL датчиков, GPS и камеры.

### Ядро

Ядро собирается из `kernel/acer/picasso/` кросс-компилятором `arm-eabi-4.8` из `prebuilts/` дерева
AOSP; результат `zImage-final` (ядро + DTB) подставляется в `boot.img` как предсобранный.
`build.sh` проверяет, что в конфигурации есть параметры, без которых Android 8.1 не запускается
(несколько устройств binder, FunctionFS, консоль на кадровом буфере).

## Установка

Собранный `picasso-81-a50x-full.zip` предназначен для TegraOwners CWM recovery:

1. скопировать zip в `/sdcard/0/Download/` на планшете;
2. в recovery выбрать установку zip и подтвердить.

Установщик форматирует раздел системы (`mmcblk0p3`), распаковывает туда содержимое zip и
записывает `boot.img` в основной загрузочный раздел (`mmcblk0p2`). **Прошивка 7.1.2 при этом
заменяется**; раздел данных (`/data`) установщик не трогает. Перед переходом с 7.1 на 8.1 сделайте
резервную копию данных и выполните очистку данных (wipe data/factory reset): данные приложений
другой версии Android несовместимы. Возврат на 7.1.2 — установка её zip заново.

Формат zip: записи создаются `python-zipfile` без data-descriptor, без подписи (CWM отклоняет
подписи test-keys), `update-binary` — первой записью.

| Раздел | Размер | Назначение |
|---|---|---|
| `mmcblk0p2` | 8 МБ | boot (ядро + ramdisk) |
| `mmcblk0p3` | 600 МБ | system |
| `mmcblk0p5` | 4 МБ | командный блок загрузчика (misc) |
| `mmcblk0p7` | 10 МБ | второй загрузочный раздел (для пробных образов) |
| `mmcblk0p8` | ~57 ГБ | data |

Вход в recovery по команде `adb reboot recovery` работает из обеих систем.

## Особенности хост-окружения (Ubuntu 22.04 / WSL2)

1. **Jack-компилятор.** Сервер Jack выписывает сертификат на `localhost`: в `~/.jack-settings`
   должно быть `SERVER_HOST=localhost`, а файлы `~/.jack-server` — с правами 600.
   `build-all-81.sh` приводит их к этому виду. В WSL2 Jack-сервер нужно запускать вручную
   (`prebuilts/sdk/tools/jack-admin start-server`) и держать открытым сеанс: при отсутствии
   активных сессий WSL останавливает процессы.
2. **Python 2.** Предсобранный `prebuilts/python/linux-x86/2.7.5` — 32-битный и без модуля zlib;
   `build-all-81.sh` заменяет его обёрткой над системным `python2.7` (пакет `python2`).
3. **Изменения public API.** После правок `frameworks/base` запускать `make update-api`,
   иначе проверка API останавливает сборку.

## Технические ограничения платформы

- **Нет NEON.** Компилятор ART для ARM32 рассчитан на NEON (векторизация, интринсики) — в патчах
  `art` эти пути отключены; VFP — только 16 двойных регистров (правка в `code_generator_arm_vixl.cc`).
  Chromium/WebView остаются на версии 54; Rust для armv7 требует NEON — платформенный код на Rust
  (Android 12+) не собирается.
- **HWC1.** Проприетарный composer NVIDIA поддерживает только HWC1; путь HWC1 в SurfaceFlinger
  удалён начиная с Android 9, поэтому 8.1 — последняя версия Android для этого устройства.
- **1 ГБ ОЗУ** — используется конфигурация Go edition (`ro.config.low_ram=true`).

## См. также

- [acer-iconia-tab-a50x-android-7-1-2](https://github.com/beeline09/acer-iconia-tab-a50x-android-7-1-2) — Android 7.1.2
- [magisk-picasso-noNEON](https://github.com/beeline09/magisk-picasso-noNEON) — Magisk v31.1 без NEON

## Лицензия

Apache 2.0 (AOSP). Проприетарные файлы не входят — используйте `extract-blobs.sh`.
