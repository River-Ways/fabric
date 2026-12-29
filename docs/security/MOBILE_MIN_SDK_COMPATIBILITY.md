# Android minimum SDK compatibility decision

Avenize currently retains Android `minSdkVersion 24` (Android 7.0) while targeting Android API 36.

MobSF flags a minimum SDK below 29 as a platform-support risk. Raising the minimum to 29 would exclude Android 7.0–9.x devices. This is a product compatibility decision, not a code-only security fix, so the existing minimum is preserved until actual device-usage evidence and an explicit product-owner decision are available.

This is **not** a security pass or an accepted waiver. Mobile security certification remains open while the scanner reports the minimum-SDK finding.

The code-level hardening in this change addresses separate issues: application backup is disabled, the activity task affinity is isolated, and fully or partially obscured touch events are rejected.
