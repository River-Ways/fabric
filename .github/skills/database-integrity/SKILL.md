---
name: database-integrity
description: Preserve tenant isolation, migration correctness and data invariants.
---

Inspect canonical migrations, schema contracts, triggers, RPC signatures, RLS, grants and callers. Check migration order/collisions, fresh replay, repeat application, supported upgrades, overload behavior, defaults/nullability, constraints, transaction/lock behavior and repair strategy. Test isolated fixtures under explicit roles/JWT claims; assert allow and deny paths and clean fixtures. Verify generated manifests deterministically against intended commit. Never use production credentials or apply production migrations without explicit authorization. Report DB version, migration range and untested paths.