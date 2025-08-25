# APK Build Helpers for KidBank

Two GitHub Actions workflows:

1) **.github/workflows/android-debug.yml** — builds a debug APK (без подписи) и загружает артефакт.
   - Не требует секретов. Подходит для быстрой установки и тестов.

2) **.github/workflows/android-release.yml** — собирает подписанный релизный APK.
   - Требуются секреты репозитория:
     - ANDROID_KEYSTORE_BASE64 — Base64 от вашего `release.keystore`
     - ANDROID_KEYSTORE_PASSWORD — пароль хранилища
     - ANDROID_KEY_PASSWORD — пароль ключа
     - ANDROID_KEY_ALIAS — алиас ключа

## Шаги
1. Создайте репозиторий и добавьте код приложения (например, `kidbank_plus`).
2. Скопируйте папку `.github/workflows` в корень репозитория.
3. Для релиза загрузите секреты, затем запустите workflow "Build Android APK (Release, signed)".
4. Скачайте APK из раздела Artifacts на странице Actions.

## Важно про офлайн
- Убедитесь, что в `android/app/src/main/AndroidManifest.xml` отсутствуют разрешения `INTERNET` и `ACCESS_NETWORK_STATE`.
- Пример манифеста без интернета — файл `AndroidManifest.sample.xml`