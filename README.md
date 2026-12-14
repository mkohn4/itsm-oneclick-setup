# IT Service Cloud: One-click employee setup

A single Salesforce Visualforce page, `OneClickSetup`, that takes a fresh IT Service (ITSM) trial org to a working
"employees ask the IT Employee Assistant, get answers, and request catalog items" state with one click.
It replaces roughly 20 manual Setup, Data Cloud and Metadata steps. It is safe to re-run: every step checks first and
skips what is already done.

This README is written for two readers: a person setting up an org, and an AI assistant (for example Claude Code)
that has been pointed at this repo and asked questions about it. If you are an assistant, read "How it works" and
"Where things live" first.

## What you get after it runs

- Incident/Problem Management and IT Service enabled, with the default data space access for the admin running it.
- Org-wide defaults raised (never lowered) so external/unified-employee users can see Incidents, Products, Catalog and Knowledge.
- A Knowledge Data Library (READY), Portal and Public data tags, the `External_Auth_User` Data Cloud access policy, and the
  Knowledge search index rebuilt. Without these, employee users get "unable to retrieve" answers.
- Laptop request approvals: approval flow, group `Laptop_Approvers`, queue `IT_Service_Desk`, bell notification,
  and the approval component on the request page.
- Product data streams, the `Product2_Home` to `Product` mapping, the search index named exactly `Product`,
  tags, and a **Refresh product catalog** button for use after you install catalog items.

## How to use it

1. Deploy (see "Deploy" below).
2. Open `/apex/OneClickSetup` as an admin in an org that has Data Cloud on.
3. Click **Run setup**. It takes about 20 minutes. Keep the tab open.
4. When Part 2 says it is ready, install the catalog items you need (for example "Request a Laptop"), then click **Refresh product catalog**.
5. Start a new chat in the portal to test.

The page keeps a timestamped **Log**. Click **Copy log** and paste it to whoever is helping you. It opens itself on a failed step.

## How it works

- **One page, no external services.** The page runs in the admin's own session. Everything is done with the org's REST API,
  the Metadata API (SOAP, called through Apex because the browser cannot call it directly), and Data Cloud APIs.
- **Steps.** The list is the `STEPS` array near the top of the page script. Each step has a function in `FNS`, a time estimate and a group
  in `META`. `runAll()` runs them in order. Each step first reads current state ("already set") and only changes what is missing.
- **Metadata deploys.** `zipStored()` builds a zip in the browser and deploys it through Metadata API `deploy`, then polls `checkDeployStatus`.
  The laptop approvals bundle is embedded in the page as `LAPTOP_FILES`.
- **Salesforce demo orgs get a few extra steps.** The page detects these at runtime (`detectDemoOrg()`): the org has Apex classes
  named `SDO%` AND a messaging channel named `Messaging_for_In_App_Web`. Only then are three extra steps added
  ("Chat setup": portal chat routing, chat answered by the IT Employee Assistant, starter IT help articles).
  In a normal trial org nothing about this is shown. Those steps exist because demo orgs ship with phone-oriented chat routing
  and a different default agent.
- **Safe by design.** Sharing changes are raise-only. Steps are idempotent. Nothing is deleted.

## Where things live

| Path | What it is |
|---|---|
| `force-app/main/default/pages/OneClickSetup.page` | The whole UI and all step logic (JavaScript inside the page) |
| `force-app/main/default/classes/OneClickSetupController.cls` | Apex helper: Metadata SOAP proxy and callout fallback |
| `force-app/main/default/classes/OneClickSetupControllerTest.cls` | Tests (10) |
| `force-app/main/default/permissionsets/DC_Default_DataSpace.permissionset-meta.xml` | Default data space access |
| `cmdb-load/` | Separate, optional browser loader for CMDB sample data (41 CIs, 49 relationships). Has its own `README.md` and `CLAUDE.md` runbook |
| `scripts/add-embedded-messaging-footer.sh` | Adds the Embedded Messaging footer to the portal (manual CLI step) |
| `scripts/enable-go-feature.js` | Helper for turning on Salesforce Go features via Metadata API |
| `docs/DESIGN.md` | Design notes and API details |
| `docs/mockup.html` | Standalone UI preview |

## Deploy

```
sf project deploy start -o <alias> -d force-app -l RunSpecifiedTests -t OneClickSetupControllerTest
```

For trial orgs that the CLI classifies as production, validate first, then quick deploy:
`sf project deploy validate ...` then `sf project deploy quick --job-id <id>`.

## Still manual on purpose

- Turn on **User Verification** on the messaging channel (Setup > Messaging Settings). It is UI-only. Without it the portal shows
  "Unable to load Embedded Messaging configuration".
- Add the Embedded Messaging footer to the portal and publish it (`scripts/add-embedded-messaging-footer.sh`).
- Attach the Knowledge library to the IT Employee Assistant, create a new agent version and activate it.
- Install catalog items such as "Request a Laptop", then click **Refresh product catalog**.
- Set a real email address on the admin user.
- In Salesforce demo orgs: end any chat stuck in "Waiting" from the chat UI, and republish the Embedded Service Deployment after routing changes.

## Troubleshooting

- **Portal chat says "Unable to load Embedded Messaging configuration"** (looks like CORS, is not): the channel's User Verification is off.
- **Chat hangs, message POST returns 504**: an old session is stuck in "Waiting". End it, then send a new message.
- **Employee gets no answers or "couldn't complete the search"**: check that the search index is named exactly `Product`,
  the Data Cloud tags are applied, and the `External_Auth_User` policy exists. The log shows each of these.
- **A step fails**: fix what the log says and click **Run setup** again. Completed steps are skipped.

## Notes for assistants working in this repo

- Never lower sharing settings or delete data in a user's org.
- Do not add Salesforce-demo-org wording to anything a trial customer sees. Those steps appear only after runtime detection.
- Keep new steps idempotent: read state, act only if missing, report "already set".
- VF merge syntax: any XML embedded in the page that contains `{!` must be escaped (`{!`) or the page will not compile.
- Verify changes with `sf project deploy validate` before a real deploy, and test on a trial org and a demo org.
