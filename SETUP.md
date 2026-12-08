# Environment Setup

## Run the App

1. Install Flutter and the platform tools for your target device.
2. From the repository root, install dependencies:
   ```bash
   flutter pub get
   ```
3. Start the app:
   ```bash
   flutter run
   ```

The app stores its profile and productivity data locally. Reminders, alarms, and timer alerts are scheduled as device-local notifications; Firebase, Google Sign-In, and remote push notifications are not configured.

## Optional Gemini Chatbot

To enable chatbot requests, create a `.env` file in the repository root containing:

```dotenv
GEMINI_API_KEY=your_gemini_api_key
```

The `.env` file is excluded by `.gitignore`. The app can start without this file, but chatbot requests need a valid key. A key shipped in a mobile app can be extracted, so use a protected backend and API restrictions for production rather than treating a bundled key as a secret.
