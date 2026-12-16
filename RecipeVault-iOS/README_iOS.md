# Family Recipe Vault — iOS (SwiftUI)

This is the native Apple iOS & iPadOS (SwiftUI, iOS 17+) port of **Family Recipe Vault**.

## Architecture Mapping (Android → Apple)

| Android (Kotlin / Compose) | Apple (Swift / SwiftUI) |
|---|---|
| Jetpack Compose + Material 3 | SwiftUI (`NavigationStack`, `TabView` / `NavigationSplitView`) |
| Room + DataStore | `LocalRecipeStore` (JSON-backed offline cache) + `UserDefaults` (`AppearancePreferencesStore`) |
| Firebase Auth + Credential Manager | Firebase Auth + `GoogleSignIn` + Sign in with Apple (`AuthenticationServices`) |
| Firebase Firestore (`ai-studio-android-recipeva-...`) | `FirebaseFirestore` (same database ID & schema) |
| Firebase AI (Gemini 3.5 Flash Lite / 3.8 Flash / 4 Hydrogen) | `FirebaseAI` + structured JSON schema (`RecipeVisionExtractor`) |
| RevenueCat Android SDK | RevenueCat iOS SDK + `RevenueCatUI` (`PaywallView` & `CustomerCenterView`) |
| Android SpeechRecognizer + TTS | `SFSpeechRecognizer` + `AVSpeechSynthesizer` (`CookingVoiceController`) |
| AlarmManager + NotificationCompat | `UNUserNotificationCenter` + `AVAudioPlayer` (`CookingTimerManager`) |
| Android `PdfDocument` | `UIGraphicsPDFRenderer` (`PdfExportGenerator`) |
| Custom Fonts (`res/font/*.ttf`) | `UIAppFonts` (`PlayfairDisplay`, `PlusJakartaSans`, `Lora`, `Outfit`, `JetBrainsMono`) |

## Setup Instructions

1. **Generate the Xcode Project** (using [XcodeGen](https://github.com/yonaskolb/XcodeGen)):
   ```bash
   brew install xcodegen
   xcodegen generate
   open RecipeVault.xcodeproj
   ```
   *(Alternatively, create a new iOS App project in Xcode 16+ targeting iOS 17.0, drag in `RecipeVault/` and `RecipeVaultTests/`, and add Swift Package dependencies for `firebase-ios-sdk`, `GoogleSignIn-iOS`, and `purchases-ios-spm`.)*

2. **Add `GoogleService-Info.plist`**:
   - Download `GoogleService-Info.plist` for your iOS app (`com.aistudio.recipevault.kqmxzp`) from the Firebase Console and add it to the `RecipeVault` target.
   - Add the `REVERSED_CLIENT_ID` URL Scheme from `GoogleService-Info.plist` under **Target → Info → URL Types** for Google Sign-In.

3. **Configure Secrets**:
   - Copy `Config/Secrets.xcconfig.example` to `Config/Secrets.xcconfig` and add your `REVENUECAT_API_KEY` (Apple App Store public SDK key) and optional `GEMINI_API_KEY`.

4. **Build & Run**:
   - Select an iPhone or iPad simulator/device running iOS 17.0+ and press `Cmd + R`.
   - Run unit tests with `Cmd + U`.
