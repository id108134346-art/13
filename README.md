# KidBank Plus (Offline)

Учебное офлайн‑приложение в духе мобильного банка: несколько карт, **перевод на карту (симуляция)**, квитанции с QR, история, редактирование баланса. Интернет **не используется**, данные в `SharedPreferences`.

> **Важно:** это НЕ Monobank и не копия их бренда. Никаких логотипов/фирменных элементов. Только похожие паттерны интерфейса. Переводы — симуляция без реальных платежей.

## Быстрая сборка APK

1. Установите Flutter: https://docs.flutter.dev/get-started/install
2. Создайте проект и замените файлы:
```bash
flutter create kidbank_plus
```
Скопируйте содержимое архива в папку проекта, заменив `lib/main.dart` и `pubspec.yaml`.
3. Зависимости:
```bash
cd kidbank_plus
flutter pub get
```
4. Удалите сетевые разрешения в `android/app/src/main/AndroidManifest.xml` (если есть):
```xml
<!-- НЕ используем интернет -->
<!-- <uses-permission android:name="android.permission.INTERNET"/> -->
<!-- <uses-permission android:name="android.permission.ACCESS_NETWORK_STATE"/> -->
```
5. Сборка релизного APK:
```bash
flutter build apk --release
```
Готовый файл: `build/app/outputs/flutter-apk/app-release.apk`

## Функции
- Несколько локальных карт (ввод номера проверяется по Луну)
- Редактирование баланса любой карты
- Перевод на карту (оффлайн): списание с вашей карты, квитанция (код + QR), запись в историю
- История переводов с просмотром квитанции
- QR вашей «карты» (учебный)
- Сброс всех данных

## Замечания
- Никаких сетевых запросов, рекламы и SDK.
- В релизной сборке подпишите APK своим ключом (`key.properties`/`signingConfig`) — инструкция на docs.flutter.dev.