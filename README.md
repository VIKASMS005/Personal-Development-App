# Personal Development App

Grow is a Flutter personal development app with local data storage, device-scheduled notifications, and an optional Gemini-powered chatbot.

## 📱 Features

- Habits, tasks, journaling, finance, calendar, and timetable tools
- Local profile state and SQLite-backed app data
- Device-local reminders, alarms, and timer notifications
- Image selection
- Optional Gemini-powered chatbot

## 🛠️ Prerequisites

Before you begin, ensure you have installed:

- **Flutter SDK** (version 3.0 or higher)
  - Download from [flutter.dev](https://flutter.dev)
- **Dart** (comes with Flutter)
- **Android Studio** or **Xcode** (for mobile development)
- **Git** (for version control)

## 📦 Installation

1. **Clone the repository:**
   ```bash
   git clone https://github.com/VIKASMS005/Personal-Development-App.git
   cd Personal-Development-App
   ```

2. **Optional: configure the chatbot.** Create a `.env` file in the project root and add your Gemini API key:
   ```dotenv
   GEMINI_API_KEY=your_gemini_api_key
   ```
   Keep an empty `.env` file for builds without a bundled key. In GrowBot, tap the key icon and choose **Test connection** to send a short test prompt to Gemini. A replacement key is used only after a successful test and lasts until the app process exits. Never paste credentials into chat. A build-time `--dart-define=GEMINI_API_KEY=...` overrides the file. Keys bundled in mobile builds can be extracted. Use a server-side proxy for public distribution. See [SETUP.md](SETUP.md) for details.

3. **Get Flutter dependencies:**
   ```bash
   flutter pub get
   ```

## 🚀 Running the App

### Run on Android:
```bash
flutter run -d android
```

### Run on iOS:
```bash
flutter run -d ios
```

### Run on Web:
```bash
flutter run -d chrome
```

### Run with a specific device:
```bash
flutter devices  # List all available devices
flutter run -d <device_id>
```

## 📁 Project Structure

```
flutter_application_1/
├── lib/
│   ├── main.dart              # App entry point
│   ├── constants/             # App constants and configuration
│   ├── models/                # Data models
│   ├── providers/             # State management (Provider pattern)
│   ├── screens/               # UI screens/pages
│   ├── services/              # Business logic and API services
│   ├── utils/                 # Utility functions and helpers
│   └── widgets/               # Reusable widgets
├── android/                   # Android native code
├── ios/                       # iOS native code
├── web/                       # Web platform code
├── pubspec.yaml               # Flutter dependencies
├── SETUP.md                   # Environment setup guide
└── README.md                  # This file
```

## 🔒 Security

- **Gemini API Key**: Keep `.env` out of version control; it is ignored by `.gitignore`.
- **Mobile app security**: A key bundled into a client app can be extracted. Use a protected backend for production secrets and apply suitable API restrictions.

For setup details, see [SETUP.md](SETUP.md).

## 📚 Dependencies

Main packages used:
- **sqflite** - Local SQLite database
- **shared_preferences** - Local settings and profile state
- **provider** - State management
- **flutter_local_notifications** - Device-scheduled notifications
- **http** - Optional Gemini chatbot
- **image_picker** - Image selection
- **connectivity_plus** - Network connectivity

See `pubspec.yaml` for the complete list of dependencies.

## 🔧 Development

### Hot Reload (while app is running):
```bash
Press 'r' in terminal to hot reload
Press 'R' to hot restart
```

### Run Tests:
```bash
flutter test
```

### Build Release APK (Android):
```bash
flutter build apk --release
```

### Build Release IPA (iOS):
```bash
flutter build ios --release
```

## 📝 Environment Variables

The only optional environment variable currently used is `GEMINI_API_KEY`, read from `.env` for chatbot requests. The app starts without it. There is no `.env.example` file in the repository; create `.env` locally if you want to enable the chatbot.

## 🤝 Contributing

Contributions are welcome! Please:

1. Create a feature branch: `git checkout -b feature/your-feature`
2. Commit your changes: `git commit -m 'Add your feature'`
3. Push to the branch: `git push origin feature/your-feature`
4. Open a Pull Request

## 🐛 Known Issues

- None currently reported

Please report any bugs you find!

## 📄 License

This project is private. Contact the owner for usage rights.

## 👤 Author

**VIKASMS005**

- GitHub: [@VIKASMS005](https://github.com/VIKASMS005)
- Repository: [Personal-Development-App](https://github.com/VIKASMS005/Personal-Development-App)

## 📞 Support

For support, please open an issue on the GitHub repository.

## 🔄 Next Steps

1. Install dependencies with `flutter pub get`
2. Optionally add `GEMINI_API_KEY` to a local `.env` file
3. Run the app with `flutter run`

Happy coding! 🎉
