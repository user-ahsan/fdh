# FDH Mega Prompt, DulhaHouse Flutter App

## Goal

Fix the FDH DulhaHouse Flutter app until everything is resolved, with zero failures left.

- Repo: the local clone at `~/workspace/fdh-fix/fdh`, branch `fix/fdh-10h-overhaul`.
- App: DulhaHouse Order Management System, Flutter offline first, Supabase project `fdh`, ref `wvyufvouxqhmzaakvaca`, URL `https://wvyufvouxqhmzaakvaca.supabase.co`.
- Demo login, for demo only: email `adil@fdh.com`, password is in `README.md` under Demo login. That email is not a real email, Supabase email confirmation is OFF.
- Target state: `flutter test` 0 failed, `flutter analyze` 0 errors, `flutter build web` succeeds, and the web login screen renders and signs in on a real network.

## Infinite Loop, Run Until Everything Is Resolved

Run this loop forever, until the target state is reached. Never stop early. Never say done while anything fails. Never leave a failing test for later. Never leave a failing build for later.

1. Run `flutter pub get`.
2. Run `flutter test`. Record the pass count and every failure, with the test name and the error.
3. Run `flutter analyze`. Record every error.
4. Run `flutter build web --release --no-web-resources-cdn`. Record success or the exact compile error.
5. Serve `build/web` and load it in a headless browser. Record whether the login screen renders and whether sign in works.
6. Fix the failing CODE for every failure found, one failure at a time, smallest fix first.
7. Re-run the full loop from step 1. Repeat forever until step 2 has 0 failed, step 3 has 0 errors, and step 4 succeeds.
8. If a run is green, run it again from a clean state (`flutter clean`, then `flutter pub get`, then the loop) before claiming done. A single green run is not proof.

## NO CHEATING

**NEVER DELETE A FAILING TEST. NEVER WEAKEN AN ASSERTION. NEVER SKIP OR IGNORE A TEST. NEVER COMMENT OUT FAILING CODE OR TESTS. NEVER MOCK AWAY A REAL NETWORK, SYNC, OR STATE FAILURE. NEVER CHANGE A TEST TO MATCH BUGGY BEHAVIOUR. NEVER USE A TODO OR PLACEHOLDER INSTEAD OF A FIX. NEVER LOWER A TIMEOUT OR LIMIT JUST TO PASS. NEVER FAKE A PASS.**

**NO CHEATING, REPEATED: if a test fails, the code is wrong, fix the code. If a test itself is wrong, prove why in the commit message, with the real spec it should match, and fix the test to match the real spec, never to match the bug. A test that always passes is a useless test, delete it only if you replace it with a test that can fail. A mocked network failure is not a network test. A skipped test is a failing test.**

## How To Run, Exact Commands

Flutter SDK is at `~/flutter-sdk/flutter/bin/flutter`. Add it to PATH first:

```
export PATH="$HOME/flutter-sdk/flutter/bin:$PATH"
cd ~/workspace/fdh-fix/fdh
git status
git log --oneline -5
```

Then:

```
flutter pub get
flutter test
flutter analyze
flutter build web --release --no-web-resources-cdn
```

Serve the web build:

```
cd ~/workspace/fdh-fix/fdh/build/web
python3 -m http.server 8901
```

Then load `http://127.0.0.1:8901` in a headless browser. Use Playwright Chromium if it is installed, otherwise use any headless Chromium available. Wait at least 45 seconds for Flutter to boot. Take a screenshot. Save the console log. Record the page title, whether the login screen shows Email, Password, Sign In, Sign Up, and no magic link, and whether sign in with the demo login succeeds.

## Try To Reach Supabase From The Headless Browser, Try Everything

The headless browser in this VM has failed before with a proxy error when calling Supabase, while curl from the same VM reached Supabase. Do not give up on web login after one proxy error. I do not care about the VM proxy failure, try everything, and record each attempt.

Try, in order, and record the result of each attempt:

1. First run `curl -s -o /dev/null -w "%{http_code}" https://wvyufvouxqhmzaakvaca.supabase.co/auth/v1/health` to prove the VM can reach Supabase at all.
2. Run the headless browser with no proxy: `NO_PROXY=*`, `no_proxy=*`, and Chromium flag `--no-proxy-server`.
3. Run it with the system proxy, using the proxy settings from the environment, and Chromium flag `--proxy-server` with the system proxy value.
4. Run it with Chromium flags `--disable-gpu --no-sandbox --disable-dev-shm-usage --disable-extensions`.
5. Retry the login click with backoff: wait 5 seconds, retry, wait 10 seconds, retry, wait 30 seconds, retry. Record each retry.
6. Try a different Chromium build if one is available, and try `flutter run -d web-server` as an alternative to a static server.
7. If the browser still cannot reach Supabase, prove it is the browser and not the code: show the curl success, show the browser console error, show the exact URL that failed, and list what still needs a real network or real device. Do not claim the login works, and do not claim it is broken, until a real network test has run.

## Production Rules

- Do not push to GitHub. Do not deploy. Do not change live Supabase data. Do not delete anything. Do not reset a password except the demo account, and only when the user asks.
- No breaking change to existing orders, customers, auth users, or user settings. No schema change without a migration that preserves existing rows. No data loss.
- Keep the custom order number field. Do not move View Order away from OrderDetailScreen.
- Do not change any elements or the order of things on any screen. Fix the UI only through colours, spacing, arrangement within the existing order, and typography.
- Never use an em dash anywhere, in code, comments, docs, UI strings, or this prompt. Use commas, periods, or short sentences instead.
- Never commit a secret, key, DSN, service role key, or password, except the demo login already in README.md, and never add a new one.

## Test Areas, 250 To 500 Cases Each

Write and keep green, 250 to 500 test cases for EACH major area, not total:

- Failing network: latency 0, 50, 100, 250, 500ms, 1s, 2s, 5s, 10s, timeout, DNS failure, SSL failure, connection refused, 400, 401, 403, 404, 409, 429 with and without Retry-After, 500, 502, 503, 504, partial response, truncated response, offline, online flapping, airplane mode, slow 3G, network change mid sync, network change mid upload.
- Syncing: queue order, FIFO, priority, dedupe, duplicate, conflict server wins and last write wins, retry backoff, max retries, queue survives restart, queue survives crash, partial sync, remote deletion soft delete, local edit after remote edit, sync debounce 500ms, 5s minimum interval, trailing sync, sync in progress, enqueue triggers sync, offline enqueue, reconnect flush once.
- State management: auth state, session refresh, expired token, transient failure, silent logout never, order state create, edit and view, settings state, language English and Urdu state, reminder state, WhatsApp stage state, dashboard state, measurement state, image state, notes state, provider disposal, hot restart, app lifecycle resume and pause.
- Many other scenarios: image limits and formats, notes 500 char cap, custom settings logo, shop and SVG, measurement SVGs, reminder pills, WhatsApp staged flow, Add to Contacts, icons, placeholders, pull to refresh, Android widget quick add, shared order screen.

Count every test case. Record the count per area in the test files and in `FINAL_REPORT.md`. Use parameterized and generated cases where honest, but each case must assert something real, no empty tests, no duplicate test names, no test that always passes.

## Records

- Update `~/workspace/fdh-fix/STATUS.md` every 30 minutes.
- Update `~/workspace/fdh-fix/FINAL_REPORT.md` and `~/workspace/fdh-fix/REQUIREMENTS.md` with per area test counts, failures found and fixed, and what still needs a real device or real network.
- Commit locally on `fix/fdh-10h-overhaul`, with clear commit messages listing test counts. Never push.

## Done Means

Done means `flutter test` 0 failed, `flutter analyze` 0 errors, `flutter build web` succeeds, the login screen renders in a headless browser, and every failure found during the loop is fixed in code, with the fix committed. Anything less is not done, keep looping.
