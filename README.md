# Portfolio

A personal portfolio built with Flutter. Project data lives in versioned JSON in this repository and is published independently from the app.

## Development

Use Flutter **3.50.3 stable** with its bundled Dart **3.14.3**. CI pins the same Flutter version.

```sh
flutter pub get --enforce-lockfile
flutter gen-l10n
flutter run -d chrome --wasm
flutter analyze
flutter test
flutter test --platform chrome test/app/site_metadata_test.dart
```

The browser test needs Chrome and checks the live document metadata; the virtual machine run skips it. CI runs it on the runner's installed Chrome right after the standard tests.

Run the app against the local content server with one command (Flutter and Python 3 available):

```sh
python3 scripts/run_local.py
python3 scripts/run_local.py --js
python3 scripts/run_local.py --port 8081 --device chrome
```

The script serves `content/` only on `127.0.0.1:8081` with CORS, UTF-8 JSON and `Cache-Control: no-store`, then runs `flutter run -d chrome --wasm` with `PORTFOLIO_CONTENT_URL=http://127.0.0.1:8081/v3/projects.json`. Use `--js` for the JavaScript build, `--port` to change the loopback port, `--device` to choose another Flutter device and `--flutter` to point to a specific Flutter executable. `Ctrl+C` stops both processes. Refresh the browser after changing content; regenerate and validate v1/v2 whenever the v3 source changes. The required content Python environment is only needed for generation/validation, not for serving.

The local app uses the production v3 content endpoint by default. To try another endpoint, pass `--dart-define=PORTFOLIO_CONTENT_URL=https://meifagundesdotcom-content-dev.web.app/v3/projects.json`.

`https://live.meifagundes.com/` is the only stream entry: the live root redirects in the same browser tab to the configured public player and offers a manual open button, while every other address, including `/watch`, is an ordinary portfolio path. Set the Meshcast **Viewer URL** from **Watch & Share → Share Link** with `--dart-define=PORTFOLIO_WATCH_URL='https://...'` when running or building. The redirect uses this URL as provided. If the value is missing or invalid, the live root shows **Stream unavailable**. Use only the public viewer URL—never an OBS publishing URL, stream key, or API token.

`flutter run` can exercise route locales. To inspect the initial HTML for each locale as served by Hosting, build and prepare the web output:

```sh
flutter build web --release --wasm
python3 scripts/prepare_web.py --output build/web --context preview
python3 scripts/validate_web_metadata.py --output build/web --context preview
```

`--context production` omits the `noindex` directive; `--context preview` adds it to all three generated pages. The flag is required so a preview can never be prepared as production by accident. Run the script tests with `python3 -m unittest discover -s scripts/tests`.

## Content

Edit only [`content/v3/projects.json`](content/v3/projects.json). It stores project descriptions in Portuguese and English, technology and concept labels, and optional highlights, context, platform and accessibility information. To associate the schema in VS Code, add `{"fileMatch":["/content/v3/projects.json"],"url":"./schemas/projects.schema.json"}` to your local `json.schemas` setting.

Use an isolated Python environment (CI uses Python 3.12):

```sh
python3 -m venv ~/.venvs/portfolio-content
source ~/.venvs/portfolio-content/bin/activate
python3 -m pip install -r scripts/requirements-content.txt
python3 scripts/generate_content.py
python3 scripts/generate_content.py --check
python3 scripts/validate_content.py
python3 -m unittest discover -s scripts/tests
```

Version the generated v1 and v2 files with their v3 source. Validation checks the schema, both legacy contracts, and whether the checked-in outputs match regeneration. The app reads v3 JSON from Firebase Hosting over HTTP. A home-screen session starts loading when its route first becomes active, loads once on success, and retries on request failure. Expanded technical details live in the session's view model by project ID and start collapsed in a new session. App-owned text stays in ARB files.

## Web hosting and publishing

`meifagundesdotcom` serves the Flutter app and the four existing demos at `/pokedex/`, `/my-quimica-lab/`, `/phaser-poc/`, and `/polaris-ai/`. The demo sources are preserved in `hosting/static/` and copied into the release output by `scripts/prepare_web.py`; the copy is byte-identical and the demos keep their own pages and cache policy.

The app serves three localized entry points from one Flutter bundle. `https://meifagundes.com/` resolves the language in the browser with Portuguese as the fallback. `/pt/` and `/en/` always load in the specified language. Hosting serves those same documents for slashless requests, either through directory slash normalization or the explicit rewrites in `firebase.json`.

`scripts/prepare_web.py` generates `index.html`, `pt/index.html` and `en/index.html` from the built Flutter shell and the ARB catalogs. Each page has a description, a canonical URL, reciprocal `hreflang` links and an Open Graph card using the existing portrait. These references use production URLs in both build contexts. `scripts/validate_web_metadata.py` checks the prepared pages, shared assets, demos and indexing directive. The Portuguese fallback in `web/index.html` and the description in `web/manifest.json` must match the Portuguese ARB.

Separate Firebase Hosting sites serve production content at `meifagundesdotcom-content.web.app` and development content at `meifagundesdotcom-content-dev.web.app`. Both are configured to serve `/v1/projects.json`, `/v2/projects.json`, and `/v3/projects.json`. The JSON endpoints allow anonymous cross-origin reads and use a 60-second cache lifetime.

GitHub Actions validates content-only changes without setting up Flutter. App changes run formatting, analysis, tests, separate Wasm and JavaScript web builds, and prepare and validate the metadata of both outputs for the publishing context of the branch; both builds are uploaded as separate one-day artifacts and only the Wasm artifact is promoted. Content changes are verified against the committed JSON after deployment; before promoting the app, `scripts/verify_hosted_content.py --branch "$GITHUB_REF_NAME"` checks all three content endpoints in that environment. Merges to `develop` update development content (the Wasm build and JavaScript verification artifact use the development v3 URL) and publish a seven-day stable app preview with `noindex`; merges to `master` publish production content and the app without it. GitHub OIDC exchanges short-lived credentials through a Workload Identity provider restricted to this repository's `develop` and `master` pushes. No Firebase credentials are stored in the repository.

Firebase Hosting configuration and site targets are in [`firebase.json`](firebase.json) and [`.firebaserc`](.firebaserc). The app site's SPA fallback loads the portfolio shell for unknown paths such as `/watch` and `/fr/`, while the localized documents and the existing static demos are served from their own files. The `meifagundes.com` and `live.meifagundes.com` domains stay attached to the existing production app site.

For CI and deployment, create a public GitHub Actions **repository variable** named `PORTFOLIO_WATCH_URL` under **Settings → Secrets and variables → Actions → Variables**. Both development and production builds read this variable. No viewer URL is stored in the repository; leaving the variable unset publishes the page in its unavailable state.

## Compatibility and rollback

The v1 and v2 content endpoints remain public for older clients and go out together with v3. A content-only update does not rebuild Flutter. Normal promotion verifies the three endpoints in the destination environment before the v3 app is published and blocks the app if the data is missing, stale or served from the wrong environment.

An authorized recovery of the previous v2 app is a separate manual operation, never an automatic exception to the publishing gate. Obtain explicit authorization for the environment, identify the previous app revision by SHA (or rebuild it with `--dart-define=PORTFOLIO_CONTENT_URL=https://meifagundesdotcom-content[-dev].web.app/v2/projects.json` and the matching `PORTFOLIO_WATCH_URL`), and prepare metadata for that environment. Confirm the v2 endpoint returns HTTP 200 with its legacy contract and correct MIME/CORS before publishing. If v2 is invalid, stop and fix data separately. Otherwise publish only the app (`firebase deploy --only hosting:app --project meifagundesdotcom` for production or `firebase hosting:channel:deploy develop --expires 7d --only app --project meifagundesdotcom` for the preview), leave the v1/v2/v3 content deployment untouched even if v3 is failing, and confirm a fresh browser session loads the v2 endpoint. To roll back data, regenerate and validate the last good v3 catalog, deploy the three endpoints together and verify after the cache window; do not remove the v3 path from cached clients.

## Architecture

The app follows a lean MVVM structure based on [Flutter's architecture recommendations](https://docs.flutter.dev/app-architecture/recommendations). Views render state and forward user actions; view models own loading, retries, and lifecycle-safe updates. Repositories map validated service data into immutable, plain Dart models. HTTP content and URL launching are injected services that isolate platform interactions. Route activation creates the home session, owned HTTP requests are cancelled on timeout or disposal, and the project list defers offscreen images while keeping card text and actions in the keyboard traversal order.

| Directory | Responsibility |
| --- | --- |
| `lib/app/` | Startup, dependency composition, app configuration, and locale-independent identity |
| `lib/models/` | Immutable project data and link types, with no Flutter or backend dependencies |
| `lib/data/` | Repository contracts, HTTP, and URL launching |
| `lib/ui/` | Views, feature view models, reusable presentation widgets, and theme |
| `lib/l10n/` | App-owned messages and generated localization configuration |
| `content/` | Versioned, Git-managed project data and translations |
| `hosting/static/` | Existing standalone web demos |
| `scripts/` | Web metadata preparation and validation, content validation, and CI contract tests |

The single-screen app does not need a use-case layer, service locator, routing framework, or third-party state-management package. Add a layer when shared or complex business logic warrants it.

## Localization

App-owned copy lives in Portuguese and English ARB catalogs, using [Flutter's ARB and gen-l10n workflow](https://docs.flutter.dev/ui/internationalization). The app follows the first supported browser language automatically at `/`, and falls back to Portuguese when none is supported. `/pt/` and `/en/` open in that language regardless of browser preference. There is no visible language selector or saved language choice. Explicit `PortfolioApp.locale` or `PortfolioBootstrap.locale` values remain available for testing.

The browser-facing metadata reads the same catalogs: `appTitle` supplies the page title, `siteDescription` the description and sharing card summary, and `sitePreviewImageAlt` the portrait's alternative text. `profileDescription` remains the visible bio and is not used for metadata. `scripts/validate_web_metadata.py` fails when the generated pages or the static manifest disagree with these messages.

To add a language, add `lib/l10n/app_<language>.arb` with the same message keys and placeholder definitions, then run `flutter gen-l10n`. For a shareable localized URL, update the route locale, Hosting rules and entry points in `scripts/web_metadata.py`, and verify the live page and prepared output.

Project names and canonical technology labels are shared across languages. Project descriptions are authored in the v3 catalog and resolved by language using plain Dart models, with Portuguese as the fallback. They can be updated independently of the app build.
