# IT Service Cloud: One-click employee setup

A Visualforce page (`OneClickSetup`) that sets up a fresh ITSM trial org in one click:
Incident/Problem Management and IT Service Enablement, default data space access, raise-only sharing defaults,
the Knowledge Data Library with Portal/Public tags and the `External_Auth_User` access policy, the KA_Knowledge index rebuild
(Part 1), then Product streams, mapping, the `Product` search index and product tags, with a **Refresh product catalog** button (Part 2).

## Contents
- `force-app/` page `OneClickSetup`, Apex `OneClickSetupController` + `OneClickSetupControllerTest` (10 tests), permission set `DC_Default_DataSpace`
- `scripts/add-embedded-messaging-footer.sh <alias> [--deploy] [--publish]` adds the Embedded Messaging footer to the portal (CLI step, not in the page)
- `docs/DESIGN.md` design and API notes; `docs/mockup.html` standalone UI preview

## Deploy
```
sf project deploy start -o <alias> -d force-app -l RunSpecifiedTests -t OneClickSetupControllerTest
```
Production-classified trial orgs: `sf project deploy validate ...` then `sf project deploy quick --job-id <id>`.
Then open `/apex/OneClickSetup` as an admin with Data Cloud on and click **Run setup** (about 20 minutes, keep the tab open).

## Troubleshooting
The page keeps a timestamped **Log** (open it, click **Copy log**). It opens itself on a failed step.
Safe to re-run: every step checks first and OWD changes are raise-only.

## Still manual on purpose
Embedded Messaging footer + publish (script above); attach the Knowledge library to the IT Employee Assistant, new version, activate;
install "Request a Laptop" then click Refresh product catalog; set a real email address.
