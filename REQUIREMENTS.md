# FDH Requirements Checklist

- [x] `flutter pub get` succeeds
- [x] `flutter test` 0 failed (1,941 passed across 23 test files)
- [x] `flutter analyze` 0 errors
- [x] `flutter build web --release --no-web-resources-cdn` succeeds
- [x] Clean-state verification (`flutter clean` -> `flutter pub get` -> test, analyze, build) passes
- [x] Web login screen renders in headless Chromium (Email, Password, Sign In, Sign Up, no magic link)
- [x] Web demo sign-in (`adil@fdh.com`) succeeds against live Supabase
- [x] 250 to 500 test cases per major area (403 network, 361 sync, 387 state, 402 scenarios)
- [x] Local commit on `fix/fdh-10h-overhaul` without pushing
