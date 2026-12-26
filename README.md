# FinTrack (TrackMe)

Offline personal finance tracker for Android, built with Flutter.

## Status

Stage 1: project setup, themes, navigation shell, database and financial
calculations. The other screens are not built yet.

## Run on your computer

The `android/` folder is generated once on your machine:

```
flutter create --platforms=android --org com.adil --project-name fintrack .
```

Then in `android/app/build.gradle.kts` set `minSdk = 29` (Android 10), and run:

```
flutter pub get
flutter test
flutter run
```

## Automatic build

Every push to `main` is analyzed, tested and built by GitHub Actions. Download
the APK from the run's **Artifacts** section.

## Accounting rules

- Money received, borrowed or repaid to you counts as income.
- Money spent, lent or repaid by you counts as expense.
- Savings deposits and withdrawals are transfers and count as neither.
- No bank balance or net position is calculated.
