# Технические решения — порт Android 8.1 для picasso

Назначение каждого патча платформы и изменений device tree. Читать перед модификацией любого
файла из списка. Патчи лежат в `patches/` — по одному на проект, полный diff от чистого
`android-8.1.0_r81`.

## art

Процессор Tegra 2 не имеет NEON и располагает только 16 двойными регистрами VFP (VFPv3-D16),
тогда как ART для ARM32 рассчитан на набор команд ARMv7 с NEON и 32 регистрами. Код,
сгенерированный с нарушением этих условий, завершается аварийно (SIGILL) при исполнении
boot-образа.

- `compiler/optimizing/loop_optimization.cc`: векторизация циклов для ARM отключена —
  векторизатор использует команды Advanced SIMD («Android assumes that ARM 32-bit always supports
  advanced SIMD»)
- `compiler/optimizing/code_generator_arm_vixl.cc`: регистры D30/D31 не выдаются как временные;
  обмены двойных значений в `ParallelMoveResolverARMVIXL` выполняются через XOR-обмен пар,
  обмен по словам через `ip` и половины S-регистров
- `compiler/optimizing/intrinsics_arm_vixl.cc`: интринсики `Integer.bitCount` и `Long.bitCount`
  отключены (реализованы через `vcnt`/`vpaddl`); без назначенных локаций вызывается обычный метод

## bionic

- `libc/Android.bp`: вариант `cortex_a9` не задаётся — ассемблерные подпрограммы каталога
  `arch-arm/cortex-a9` требуют NEON; в блоке `cortex_a15` путь `krait/strcmp.S` заменён на
  `cortex-a15/strcmp.S` (реализация без NEON)
- `libc/arch-arm/generic/bionic/memchr.S`: реализация без NEON
- `libc/dns/net/hosts_cache.{c,h}`, `getaddrinfo.c`, `sethostent.c`: кеш DNS
  (подхватывается правилом `dns/**/*.c`)
- `libc/include/paths.h`: `_PATH_BSHELL2 = "/sbin/sh"` — совместимость со старыми бинарниками
- `libc/private/bionic_tls.h`, `libc/upstream-netbsd/lib/libc/gen/popen.c`: правки сборки
- `linker/linker.cpp`: инфраструктура `LD_SHIM_LIBS`, обработка `R_ARM_COPY` у non-PIE,
  разрешение textrel — нужны проприетарным библиотекам эпохи ICS
- `linker/linker_main.cpp`: чтение `LD_SHIM_LIBS` из окружения
- `linker/linker_soinfo.h`: `for_each_matching_shim()`
- `linker/linker_non_pie.{cpp,h}`: поддержка исполняемых файлов non-PIE по списку
  (`device/samsung/p4-common/include/linker_non_pie_executables.h`)
- `linker/Android.bp`: `linker_non_pie.cpp` в источниках, `-Os` для ARM, путь к заголовку списка
- `libc/NOTICE`: обновлён под изменённые источники

## build/make

- `core/combo/arch/arm/armv7-a.mk`: `ARCH_ARM_HAVE_NEON` пусто, `-mcpu=cortex-a9`,
  `-mfloat-abi=softfp -mfpu=vfpv3-d16`
- `core/Makefile`: `INTERNAL_KERNEL_CMDLINE` без `buildvariant`; ветка сборки `boot.img` под
  `BOARD_CUSTOM_BOOTIMG_MK`; `PRODUCT_BUILD_PROP_OVERRIDES` в `build.prop`
- `core/config.mk`, `core/definitions.mk`, `core/tasks/kernel.mk`: сборка `boot.img` и вспомогательные
  правила (укороченный вариант CyanogenMod)
- `core/product.mk`, `core/product_config.mk`: переменная `PRODUCT_BUILD_PROP_OVERRIDES`
- `envsetup.sh`: `fixup_common_out_dir` — общий каталог `out/target/common` при сборке нескольких устройств
- `target/product/core.mk`: `Browser` вместо `Browser2`, добавлен `BuiltInPrintService`
- `tools/releasetools/{edify_generator,ota_from_target_files}.py`: совместимость с updater
  старого CWM

## frameworks/base

- `cmds/bootanimation/BootAnimation.{cpp,h}`: контекст GLES 2.0 (драйвер Tegra 2 не создаёт
  контекст ES 1.x), эмуляция fixed-function через `gles1_compat`, декодирование кадров на лету,
  поддержка тем bootanimation
- `cmds/bootanimation/gles1_compat.{cpp,h}`: шим GLES1 на GLES2
- `cmds/bootanimation/Android.mk`: `gles1_compat.cpp` в `libbootanimation`, `libGLESv2` в shared libraries
- `cmds/bootanimation/bootanim.rc`: `ioprio rt 4`
- `core/jni/com_android_internal_os_Zygote.cpp`: `EnableTcg`/`PreloadTcg` — предзагрузка
  транслятора для управления GPU carveout не-system-server процессами
- `core/java`, `core/res/res`, `packages/SystemUI`, `packages/SettingsLib`: правки ресурсов и
  надстроек, перенесённые из дерева 7.1 (темы, раскладки SystemUI, удалены ресурсы advanced reboot)

## frameworks/native

- `services/surfaceflinger/SurfaceFlinger_hwc1.cpp`, `SurfaceFlinger.{cpp,h}`: реализация HWC1
  из LineageOS 15.1 (путь HWC2 не компилируется при `TARGET_USES_HWC2=false`), `ro.sf.hwrotation`
  в `getDisplayInfo()`
- `services/surfaceflinger/DisplayDevice.{cpp,h}`, `Layer.cpp`: `EGL_NEEDS_FNW`
  (FramebufferNativeWindow), `ro.sf.hwrotation`
- `libs/ui/FramebufferNativeWindow.{cpp,h}`, `libs/ui/Android.bp`: прямой доступ к кадровому буферу
  без gralloc-аллокаций
- `libs/binder/Parcel.{cpp,h}`: правки формата
- `opengl/libs/EGL/eglApi.cpp`, `opengl/libs/Android.bp`: `WORKAROUND_BUG_10194508` в
  `getNativePixelFormat()` — драйвер Tegra 2 сообщает корректный формат через `EGL_NATIVE_VISUAL_ID`
- `build/tablet-dalvik-heap.mk`: размеры кучи

## frameworks/opt/net/wifi

- `WifiNative.java`, `WifiStateMachine.java`, `jni/com_android_server_wifi_WifiNative.cpp`:
  native `setMode()` — заглушка (возвращает истину); полноценная HIDL-обёртка над bcmdhd не сделана

## system/core

- `adb/shell_service.cpp`: если `/system/bin/sh` отсутствует, команды запускаются через
  `_PATH_BSHELL2` (`/sbin/sh`) — так работает adb в recovery и в раннем ramdisk
- `init/init.cpp`, `init/Android.mk`: `TARGET_IGNORE_RO_BOOT_REVISION` — свойство
  `ro.boot.revision` не проверяется
- `rootdir/init.environ.rc.in`: `LD_PRELOAD=/system/lib/libnullguard.so` — NULL-безопасные
  `str*` для проприетарных библиотек эпохи ICS
- `rootdir/init.rc`: удалена служба `flash_recovery`
- `libcutils/Android.bp`, `libcutils/atomic.c`: возвращены `android_atomic_*` — функции удалены из
  AOSP 8.1, а `gralloc.tegra.so` и `hwcomposer.tegra_v0.so` их импортируют
- `libcutils/fs_config.cpp`: права 00755 на `system/etc/init.d/*`

## system/sepolicy

- `private/app.te`: права чтения `theme_data_file`
- `private/untrusted_app.te`: kernel module_request
- `private/domain.te`: исключения `ics_blob_file` убраны (обрабатываются в политике устройства)
- `private/property_contexts`, `private/seapp_contexts`, `private/service_contexts`,
  `public/property.te`, `public/service.te`: типы `theme_prop` и `interfacer_service`

## system/vold, system/bt, packages/apps/ExactCalculator

- `system/vold/cryptfs.cpp`: проверка `fstab_rec` на NULL в `isConvertibleToFBE()`
- `system/bt/build/secondary/third_party/libchrome/BUILD.gn`: набор исходников libchrome,
  собираемых для `system/bt`
- `packages/apps/ExactCalculator`: заменённая версия приложения (без экрана истории вычислений)

## device/huawei/angler, device/lge/bullhead, hardware/qcom/bt, hardware/qcom/display

- в `Android.mk` закомментировано `LOCAL_CLANG := false`: модули собираются clang, как остальное
  дерево

## device/acer/picasso

- `device.mk`: HIDL-обёртки, которых требует каркас 8.1 — `graphics.allocator@2.0`,
  `graphics.mapper@2.0`, `audio@2.0`, `audio.effect@2.0`, `keymaster@3.0`, а также `light@2.0`,
  `power@1.0`, `vibrator@1.0` (типовые реализации AOSP поверх модулей `lights.picasso.so`,
  `power.p3.so`, `vibrator.default.so`); без `audio.effect@2.0` аудиослужба завершается, а
  `system_server` бесконечно ждёт её. Прошивки Broadcom берутся из
  `vendor/acer/picasso/proprietary` (поток извлечения), как остальные проприетарные файлы
- `audio_effects.xml`: конфигурация звуковых эффектов в формате, который читает обёртка
  `audio.effect@2.0` (старый `audio_effects.conf` каркас 8.1 не читает); библиотеки эффектов —
  программные из AOSP
- `picasso.mk`: `ro.logd.size=8M` — буфер журнала задаётся в ramdisk, пока `init` ещё не читает
  свойства системы
- `rootdir/etc/init.picasso.usb.rc`: точка монтирования FunctionFS для adbd — `/dev/usb-ffs` с
  правами 0771 (adbd 8.1 работает от uid shell и обращается к `/dev/usb-ffs/adb/ep0`), каталог
  `adb`, монтирование `functionfs`, псевдоним функции
- `bootanimation/bootanimation.zip`, `bootanimation/splash.raw`: анимация и заставка

Обёртка датчиков `android.hardware.sensors@1.0` не включена: модуль `sensors.tegra.so` аварийно
завершается при отключении датчика освещённости из процесса-службы, чем вызывает перезапуск
`system_server`.

## device/samsung/p4-common

- `BoardConfigCommon.mk`: `BOARD_PLAT_PRIVATE_SEPOLICY_DIRS` (политика устройства объединена с
  закрытой частью платформенной), `TARGET_NO_RECOVERY=true`, `MALLOC_SVELTE=true`
- `sepolicy/`: домены `crash_dump` и `tombstoned` вместо `debuggerd`, `theme.te`, `interfacer.te`,
  объявления типов `ics_blob_file`, `theme_data_file`; `gpsd.te` отсутствует
- `include/linker_non_pie_executables.h`: список non-PIE исполняемых файлов
- `libstagefrighthw/Android.mk`: добавлена `liblog`
- `rootdir/etc/init.p3.rc`: пары `LD_SHIM_LIBS` без `libgui_shim.so`
- `p4-common.mk`: `camera.tegra` закомментирована, `egl.cfg` через `PRODUCT_COPY_FILES`
- `hwc/`: графический стек NVIDIA, `libnullguard`

## kernel/acer/picasso

Ядро 3.8.13 общее с портом 7.1 (исправления таблицы разделов eMMC и сопроцессора AVP). Отличия,
нужные Android 8.1:

- `drivers/staging/android/{binder.c,binder_trace.h,Kconfig}`,
  `include/uapi/linux/{Kbuild,android/binder.h}`: драйвер binder с несколькими контекстами
  (`binder`, `hwbinder`, `vndbinder`) — HIDL открывает только `/dev/hwbinder`
- `drivers/usb/gadget/{Kconfig,g_ffs.c}`: FunctionFS отдельной опцией — adbd 8.1 использует
  гаджет FunctionFS
- `arch/arm/configs/picasso_a501_81_defconfig`: `CONFIG_ANDROID_BINDER_DEVICES="binder,hwbinder,vndbinder"`,
  `CONFIG_USB_FUNCTIONFS=y`, `CONFIG_FRAMEBUFFER_CONSOLE=y`,
  `CONFIG_FRAMEBUFFER_CONSOLE_DETECT_PRIMARY=y`, `CONFIG_CMDLINE` с `androidboot.selinux=permissive`,
  `console=tty0 loglevel=7`, без `fbcon=map:10`

Хост-инструменты (`scripts/dtc/dtc`, `scripts/mod/modpost`, `scripts/basic/fixdep`,
`scripts/sortextable`, `scripts/selinux/*/…`, `scripts/kconfig/zconf.*`, `scripts/kallsyms`,
`scripts/conmakehash`) входят в собранном виде: их исходники не компилируются GCC 10+.

## Известные ограничения

- Wi-Fi: `setMode` — заглушка; нужна реализация `android.hardware.wifi@1.0` над bcmdhd
- Bluetooth: обход мусорных байтов BCM4329 не перенесён (HCI-слой переписан)
- Датчики: модуль Acer аварийно завершается в службе; HIDL-обёртка не включена
- Камера: HAL отключён
- GPS: домен `gpsd` отсутствует, HIDL-обёртка не подключена
- Телефония/STK: стоковый AOSP
