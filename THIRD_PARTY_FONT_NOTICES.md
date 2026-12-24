# Third-party font notices

Avenize self-hosts these variable font families through Fontsource packages, bundled by Vite into the application's own asset origin:

| Family | Package | Version | License |
|---|---|---:|---|
| Newsreader | `@fontsource-variable/newsreader` | 5.3.1 | SIL Open Font License 1.1 |
| Plus Jakarta Sans | `@fontsource-variable/plus-jakarta-sans` | 5.3.1 | SIL Open Font License 1.1 |
| JetBrains Mono | `@fontsource-variable/jetbrains-mono` | 5.3.1 | SIL Open Font License 1.1 |

The font packages contain their upstream font files and license notices. Upstream source: Fontsource, https://github.com/fontsource/font-files. The Avenize runtime imports only the variable weight styles required by the constitution; it does not request Google Fonts at runtime.
