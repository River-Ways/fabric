# Secret-scanner exception: vendored Tesseract.js Core

Two generated Emscripten JavaScript wrappers contain byte sequences that match the AWS access-key identifier pattern. The files were compared byte-for-byte with the upstream `naptha/tesseract.js-core` repository at tag `v7.0.0` on 2026-12-25; both files matched exactly.

Only these exact paths are excluded from secret detection:

- `public/tesseract/tesseract-core-lstm.wasm.js`
- `public/tesseract/tesseract-core-relaxedsimd-lstm.wasm.js`

The matched strings occur inside the embedded WebAssembly payload, not in credential configuration. The exception is path-specific, not a global AWS-key suppression.

When upgrading Tesseract.js Core, remove or revalidate this exception. Do not reuse it for other files, versions or generated assets. Any new secret finding outside these exact files must be investigated and, if genuine, rotated and remediated.
