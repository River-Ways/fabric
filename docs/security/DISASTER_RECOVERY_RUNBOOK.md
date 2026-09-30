# Avenize Disaster Recovery Runbook

Define and review RPO/RTO for database, storage, application deployment and critical integrations.

## Recovery sequence
1. declare incident
2. freeze destructive operations where practical
3. identify last known-good state
4. restore or rollback
5. re-run migration and integrity checks
6. verify RLS and authorization
7. verify payment and entitlement integrity
8. verify storage access
9. run critical business journeys
10. reopen traffic
11. retain timestamped evidence

A backup is not considered verified until a restoration exercise succeeds.
