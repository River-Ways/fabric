/// <reference types="vite/client" />

interface ImportMetaEnv {
  readonly VITE_TURNSTILE_SITE_KEY?: string
  readonly VITE_REQUIRE_TURNSTILE?: string
}

interface ImportMeta {
  readonly env: ImportMetaEnv
}
