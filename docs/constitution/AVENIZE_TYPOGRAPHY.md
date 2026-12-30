# Avenize Typography

## Approved type roles

- **Fraunces Variable** — editorial display, marketing headlines and selected campaign moments.
- **Inter Variable** — product UI, body copy, controls, labels and numeric business data.
- **JetBrains Mono Variable** — code, technical identifiers and fixed-width data.

Plus Jakarta Sans and Newsreader are acceptable alternatives only when separately bundled and reviewed; the shipped default remains Fraunces + Inter + JetBrains Mono.

## Delivery

Fonts are self-hosted through Fontsource packages and copied into `public/fonts` for static marketing pages. The app imports the bundled Fontsource styles. No Google Fonts or other third-party runtime font requests are permitted.

Current pinned packages:

- `@fontsource-variable/fraunces` 5.3.2 — SIL Open Font License 1.1
- `@fontsource-variable/inter` 5.3.2 — SIL Open Font License 1.1
- `@fontsource-variable/jetbrains-mono` 5.3.1 — SIL Open Font License 1.1

The asset generator copies the required Latin variable font files and their license notices. The brand asset validator verifies their presence and non-empty size.

## Usage

Use Fraunces selectively for editorial hierarchy. Use Inter for dense product information and controls. Use JetBrains Mono only where fixed-width alignment or code semantics help. Preserve readable line lengths, accessible sizing and tabular figures for financial values where appropriate.
