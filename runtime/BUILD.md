# Сборка SWME Mobile для Android

На Android QuickJS и кодировщик OGG загружаются через RuntimeBridge.java и host.c. У панелей отдельные окружения QuickJS и ограничения ресурсов. Они работают в процессе приложения. Уязвимость в нативной библиотеке может привести к падению редактора или доступу к его данным. ОС не изолирует отдельные модули друг от друга. Независимого аудита не было.


Для сборки потребуются [экспортёр Godot и Android SDK](https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_android.html). Использованы Godot 4.8 stable, JDK 21, Android SDK 36 и Build Tools 36.1.0. Получите исходные android_debug.apk и android_release.apk от Godot 4.8. Из папки проекта подготовьте отдельную копию шаблонов. Оригиналы не изменяются.

```powershell
.\runtime\android\Prepare-Templates.ps1 -Original C:\GodotTemplates\4.8.stable -Destination C:\SWME-Templates
```

В настройках Android в Godot выберите созданные APK как Custom Template Debug и Release для проекта. Проверьте пути к JDK и SDK, импортируйте проект и выполните экспорт. Обычный шаблон Godot не содержит мост к QuickJS. В prebuilt лежат DEX и две библиотеки, использованные в сборке. Для их пересборки применялись javac с уровнем 11, D8 с min-api 24 и NDK 29.0.14206865 с выравниванием 16 КиБ. Файл host.c компилируется вместе с QuickJS, libogg и libvorbis, включая config.h. Для публикации потребуется собственный ключ выпуска. Секреты в проект не включены.

## Зависимости

| Исходники | SHA-256 загруженного архива |
| --- | --- |
| [QuickJS 2026-06-04](https://bellard.org/quickjs/quickjs-2026-06-04.tar.xz) | b376e839b322978313d929fd20663b11ba58b75df5a46c126dd19ea2fa70ad2a |
| [libogg 1.3.5](https://downloads.xiph.org/releases/ogg/libogg-1.3.5.tar.xz) | c4d91be36fc8e54deae7575241e03f4211eb102afb3fc0775fbbc1b740016705 |
| [libvorbis 1.3.7](https://downloads.xiph.org/releases/vorbis/libvorbis-1.3.7.tar.xz) | b33cc4934322bcbf6efcbacf49e3ca01aadbea4114ec9589d1b1e9d20f72954b |

При тестировании мобильной сцены из Godot на Windows используются swme-js.exe и swme-ogg.exe. Android использует отдельный мост. Эти два файла не включаются в APK.
