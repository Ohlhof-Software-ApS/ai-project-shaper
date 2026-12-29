/// Micro Shaper v2.1: the house seed files of the environment layer — the
/// third layer of the Astro lesson (code / dependencies / environment). The
/// model owns code, commands own dependencies, these templates own the
/// environment: `.env.example`, compose, Dockerfile, the Vite proxy, the
/// Flutter `Env`. `{{name}}` is the project folder name (assumption a8: API
/// 8090, Postgres 5433, Vite 5174, relative `/api` base, no invented hosts).
class RecipeSeeds {
  RecipeSeeds._();

  /// The placeholder every template may use for the project folder name.
  static const String kPlaceholder = '{{name}}';

  /// `.env.example` of the shelf API — discrete DB_* variables, one comment per key.
  static const String kDartApiEnvExample = r'''# Local development defaults. Copy to .env and adjust; .env is git-ignored.

# HTTP port the shelf server listens on.
PORT=8090

# Postgres connection - discrete variables, no connection URL.
DB_HOST=localhost
DB_PORT=5433
DB_NAME={{name}}
DB_USER={{name}}
DB_PASSWORD=dev_local_only

# Writable data directory (uploads, caches), relative to the project root.
DATA_DIR=./data

# Folder with forward-only SQL migrations, applied at boot in lexicographic order.
MIGRATIONS_DIR=migrations

# Include error details in API responses (true only for local development).
API_DEBUG_ERRORS=true

# Secret used to sign auth tokens - replace before any non-local deployment.
AUTH_TOKEN_SECRET=dev_only_change_me

# Comma-separated origins allowed by CORS (the Vite dev server by default).
ALLOWED_ORIGINS=http://localhost:5174
''';

  /// `docker-compose.dev.yml` — the local Postgres only; the API runs via `dart run`.
  static const String kDartApiComposeDev = r'''# Local development database only - the API itself runs with `dart run bin/server.dart`.
services:
  db:
    image: postgres:16-alpine
    container_name: {{name}}_db
    restart: unless-stopped
    ports:
      - "5433:5432"
    environment:
      POSTGRES_DB: {{name}}
      POSTGRES_USER: {{name}}
      POSTGRES_PASSWORD: dev_local_only
    volumes:
      - {{name}}_db_data:/var/lib/postgresql/data
    healthcheck:
      test: ["CMD-SHELL", "pg_isready -U {{name}} -d {{name}}"]
      interval: 5s
      timeout: 3s
      retries: 10

volumes:
  {{name}}_db_data:
''';

  /// `Dockerfile` of the shelf API — AOT build stage, slim runtime with an unprivileged user.
  static const String kDartApiDockerfile = r'''# Stage 1: resolve dependencies and compile the server to a native executable.
FROM dart:stable AS build
WORKDIR /app
COPY pubspec.* ./
RUN dart pub get
COPY . .
RUN dart pub get --offline
RUN dart compile exe bin/server.dart -o bin/server

# Stage 2: minimal runtime - no Dart SDK, unprivileged user, migrations next to the binary.
FROM debian:bookworm-slim
RUN apt-get update \
  && apt-get install -y --no-install-recommends ca-certificates curl \
  && rm -rf /var/lib/apt/lists/*
RUN useradd --uid 1000 --create-home --shell /usr/sbin/nologin appuser
WORKDIR /app
COPY --from=build --chown=appuser:appuser /app/bin/server /app/bin/server
COPY --from=build --chown=appuser:appuser /app/migrations/ /app/migrations/
USER appuser
EXPOSE 8090
CMD ["/app/bin/server"]
''';

  /// `migrations/001_init.sql` — the migration ledger itself, forward-only.
  static const String kDartApiMigration001 = r'''-- Forward-only migrations: every file in this folder is applied at boot in
-- lexicographic order, each exactly once (tracked in schema_migrations).
-- Never edit an applied migration - add the next numbered file instead.

CREATE TABLE IF NOT EXISTS schema_migrations (
  name TEXT PRIMARY KEY,
  applied_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
''';

  /// `.gitignore` of the shelf API.
  static const String kDartApiGitignore = r'''# Local secrets - copy .env.example to .env, never commit it.
.env

# Dart tooling and build output.
.dart_tool/
build/

# Local writable data (DATA_DIR).
data/

# Compiled server binary (dart compile exe / Dockerfile).
bin/server
''';

  /// `lib/.gitkeep` — the template creates no lib/, but lib is a writable scope
  /// and every scope folder must exist when the anchor config resolves.
  static const String kLibGitkeep = '';

  /// `vite.config.ts` — React + Tailwind plugins, port 5174, `/api` proxied to the API.
  static const String kViteConfig = r'''import { defineConfig } from 'vite';
import react from '@vitejs/plugin-react';
import tailwindcss from '@tailwindcss/vite';

// Dev server on 5174; every request to /api is proxied to the local shelf API,
// so the client uses the relative '/api' base in development and production alike.
export default defineConfig({
  plugins: [react(), tailwindcss()],
  server: {
    port: 5174,
    proxy: {
      '/api': {
        target: 'http://localhost:8090',
        changeOrigin: false,
      },
    },
  },
});
''';

  /// `src/index.css` — Tailwind v4 entry.
  static const String kViteIndexCss = '@import "tailwindcss";\n';

  /// `src/api/client.ts` — the relative API base and the one fetch wrapper.
  static const String kViteApiClient = r'''/** Relative API base: the Vite dev proxy and the production reverse proxy both map /api to the API. */
export const API_BASE = '/api';

/** Error thrown by apiFetch for a non-2xx response; carries the HTTP status and the raw body text. */
export class ApiError extends Error {
  /** HTTP status code of the failed response. */
  readonly status: number;
  /** Raw response body (text) for diagnostics. */
  readonly body: string;

  constructor(status: number, body: string) {
    super(`API request failed with status ${status}`);
    this.name = 'ApiError';
    this.status = status;
    this.body = body;
  }
}

/** Fetches `${API_BASE}${path}` as JSON and returns the parsed body typed as T; throws ApiError when the response is not ok. */
export async function apiFetch<T>(path: string, init?: RequestInit): Promise<T> {
  const response = await fetch(`${API_BASE}${path}`, {
    ...init,
    headers: {
      Accept: 'application/json',
      ...(init?.body !== undefined ? { 'Content-Type': 'application/json' } : {}),
      ...(init?.headers ?? {}),
    },
  });
  if (!response.ok) {
    throw new ApiError(response.status, await response.text());
  }
  if (response.status === 204) {
    return undefined as T;
  }
  return (await response.json()) as T;
}
''';

  /// `lib/config/env.dart` — the Flutter build-time environment.
  static const String kFlutterEnv = r'''/// Build-time environment of the app.
///
/// `apiBase` is read from `--dart-define=API_BASE=...`:
/// - iOS simulator: the default `http://localhost:8090` reaches the API on the Mac.
/// - Android emulator: pass `--dart-define=API_BASE=http://10.0.2.2:8090`.
/// - Real device: use the LAN IP of the Mac, e.g. `http://192.168.1.20:8090`.
/// - Production: pass the public API URL via `--dart-define` in the build.
class Env {
  Env._();

  /// Base URL of the API without trailing slash, e.g. `http://localhost:8090`.
  static const String apiBase = String.fromEnvironment('API_BASE', defaultValue: 'http://localhost:8090');
}
''';

  /// Seed path → template of the shelf API (rendered per project).
  static const Map<String, String> dartApiSeeds = <String, String>{
    '.env.example': kDartApiEnvExample,
    'docker-compose.dev.yml': kDartApiComposeDev,
    'Dockerfile': kDartApiDockerfile,
    'migrations/001_init.sql': kDartApiMigration001,
    '.gitignore': kDartApiGitignore,
    'lib/.gitkeep': kLibGitkeep,
  };

  /// Seed path → template of the Vite React TS app (written AFTER `npm install`).
  static const Map<String, String> viteSeeds = <String, String>{
    'vite.config.ts': kViteConfig,
    'src/index.css': kViteIndexCss,
    'src/api/client.ts': kViteApiClient,
  };

  /// Seed path → template of the Flutter app.
  static const Map<String, String> flutterSeeds = <String, String>{
    'lib/config/env.dart': kFlutterEnv,
  };

  /// [template] with every `{{name}}` replaced by [name].
  static String render(String template, String name) => template.replaceAll(kPlaceholder, name.trim());

  /// Every template of [templates] rendered for [name] (same keys).
  static Map<String, String> renderAll(Map<String, String> templates, String name) {
    final out = <String, String>{};
    templates.forEach((path, template) => out[path] = render(template, name));
    return Map.unmodifiable(out);
  }
}
