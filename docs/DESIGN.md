# One-click "Knowledge for employees" Data Cloud setup: design (research only)

Date: 2026-11-24. Status: research and design. No org was changed. Only GETs were run, against `itsmClone2` and `itsm_trial_clone3`. Nothing was deployed.

## 1. Bottom line

- **The REST work is feasible and already proven.** Tags and the policy are plain `/ssot/data-governance/*` REST calls. There is no metadata type, Flow action, or `ConnectApi` Apex class for them (see section 3).
- **The only hard problem is auth.** Apex in the clone has no zero-click way to call its own `/ssot` REST API.
  - `UserInfo.getSessionId()` from a Lightning/LWC/Flow context returns a session with no API access. Salesforce docs say so explicitly: "sessions obtained in a Lightning Experience context ... don't have API access", and "By security policy, sessions created by Lightning components aren't enabled for API access. ... Using a named credential ... allows you to carefully and selectively bypass this restriction."
  - So a Named Credential is the sanctioned route. But its URL contains the My Domain, which is different in every Trialforce clone.
- **Recommendation (two tiers):**
  - **Tier 1 (ship first, proven, 0 in-org clicks): a facilitator or participant CLI script.** One command per clone: `scripts/apply-knowledge-governance.sh <alias>`. It does the same GET and POST calls described below. It needs no org components, so it also works in clones that lack the base-org code. This is where the Product-search-index fix already lives (`poc-clone/scripts`).
  - **Tier 2 (the in-org button): a Lightning app page with an LWC plus an Apex `Queueable` chain, calling `callout:DC_Self`.**
    - `DC_Self` is a Named Credential and External Credential (OAuth 2.0 Authorization Code, "Salesforce" style, via an External Client App).
    - Cost per clone: about **6 participant clicks, once**. Section 5 lists them. Then the button is truly one click, and it is re-runnable.
  - **Spike worth 30 minutes first (could make Tier 2 zero-setup): a Visualforce page that makes the REST calls from the browser with `{!$Api.Session_ID}`.** See alternative C. It is unproven.
- **Biggest blocker:** self-call auth with a per-clone My Domain.
  - The Named Credential URL can't be set from Apex. `Metadata.Operations.enqueueDeployment` only deploys custom metadata types, so it can't write NamedCredential or RemoteSiteSetting.
  - It can't be baked into the template either. The base org's domain is not the clone's domain.
- **Second blocker: Data Cloud availability.** The base is Enterprise Edition without Data Cloud, so the tool can't be tested there (FUNCTIONALITY_NOT_ENABLED). Testing must happen in a clone.

## 2. Discovered object names (verified by GET on itsmClone2, 2026-11-24)

Tag names: `ExternalData.Visibility.Portal` (tagId `ae:dgt:eda:vis:portal`) and `ExternalData.Visibility.Public` (tagId `ae:dgt:eda:vis:public`).

| Workshop term | API name (use in `objectName`) | Kind |
|---|---|---|
| KA_Knowledge_chunk__dlm | `KA_Knowledge_chunk__dlm` | DMO (search-index chunk) |
| KA_Knowledge_index__dlm | `KA_Knowledge_index__dlm` | DMO (search-index) |
| Knowledge Article Version | `ssot__KnowledgeArticleVersion__dlm` | DMO (standard) |
| DataCategorySelectionCustom | `DataCategorySelectionCustom__dlm` | DMO |
| KA_Knowledge_chunk (DLO) | `KA_Knowledge_chunk__dll` | DLO |
| KA_Knowledge_index (DLO) | `KA_Knowledge_index__dll` | DLO |
| Knowledge_kav_Home | `Knowledge_kav_Home__dll` | DLO |

Notes:
- The DLO suffix is `__dll`, not `__dlo`. The DMO suffix is `__dlm`.
- Other DLOs exist: `DataCategory_Home__dll`, `DataCategoryGroup_Home__dll`, `DataCategorySelection_Home__dll`. They are **not** in the workshop list and are **not** tagged in itsmClone2. Leave them alone.
- `GET /ssot/data-lake-objects` returns the key `dataLakeObjects`. `GET /ssot/data-model-objects` returns the key `dataModelObject` (singular). The DMO list is slow (a `limit=200` call exceeded 120 s) and returns only 50 per page. Prefer a direct `GET /ssot/data-model-objects/{name}`, which also returns `fields[]`. The same direct GET for a DLO returned `dataLakeObjects` with 0 fields in my test. Verify existence by `.dataLakeObjects|length>0`; get DLO field names from the DLO collection entry.
- **Existing tag-assignment pattern in itsmClone2 (the UI-created reference):**
  - Each tagged object has **one object-level assignment** (`fieldName` absent) **plus one assignment per field**, for each of the two tags. Example: `KA_Knowledge_index__dlm` has 13 fields and 14 assignments per tag.
  - Counts per tag: `KA_Knowledge_chunk__dlm` 16, `KA_Knowledge_index__dll` 14, `KA_Knowledge_index__dlm` 14, `KA_Knowledge_chunk__dll` 16, `Knowledge_kav_Home__dll` 35, `ssot__KnowledgeArticleVersion__dlm` 42, `DataCategorySelectionCustom__dlm` 13.
  - So **the UI "tag object" action cascades to all fields**, and the REST tool must do the same. This matters for the Portal-tag policy variant: its rule matches `ENTITYTYPE` OBJECT **or** FIELD, and fields without a tag would stay hidden.
  - Total of about 300 POSTs: roughly 170 for the DMOs and 130 for the DLOs.
- `ssot__KnowledgeArticleVersion__dlm` in itsmClone2 has Portal and Public, same as the workshop. (A Public-only subset was seen on one page of results, so verify both tags are present in the idempotency check, not just "any assignment".)
- Tags can be assigned to an object whose field list is stable at the time of tagging. If Knowledge later adds fields (re-sync), the new fields are untagged. The tool must be re-runnable for that reason.

## 3. API calls (all `v67.0`; same path family, same-org)

### 3.1 Prerequisite and idempotency GETs
```
GET /services/data/v67.0/ssot/data-model-objects/{dmoName}          -> 200 with .dataModelObject[0].fields[].name, or 404/error if absent
GET /services/data/v67.0/ssot/data-lake-objects/{dloName}           -> .dataLakeObjects (empty if absent)
GET /services/data/v67.0/ssot/data-governance/tag-assignments?limit=200&offset=N
```
- Tag-assignment GET response shape: `{count, currentPageUrl, limit, nextPageUrl, offset, tagAssignments:[{id, objectName, objectLabel, fieldName?, fieldLabel?, tagFullyQualifiedName, tagFullyQualifiedLabel, tagId, tagLabel, tagName}]}`.
- A server-side `objectName=` filter did **not** work reliably in my one test (response was an array, not the envelope). **Do not rely on it.** Page the full list once, build a `Set` of `objectName|fieldName|tagFQN`, and diff.
- `GET /ssot/data-governance/tags` returns the tag catalogue (envelope key `tags`). Use it to confirm both Visibility tags exist.
- `GET /ssot/data-governance/access-policies` returns `{currentPageUrl, records, totalSize}`.
  - **Surprise:** in itsmClone2 it returned `records: []`. The policy was there earlier (it was backed up), so it was deleted or never persisted in that org.
  - `itsm_trial_clone3` has `External_Auth_User` (totalSize 1; `status` was null in the list view, so check the single-policy GET for the active state).
- Idempotency key for the policy is `name == "External_Auth_User"`.

### 3.2 Tag POST (proven in the earlier session)
```
POST /services/data/v67.0/ssot/data-governance/tag-assignments
{"objectName":"KA_Knowledge_index__dlm","tagFullyQualifiedName":"ExternalData.Visibility.Portal"}                        // object level
{"objectName":"KA_Knowledge_index__dlm","fieldName":"RecordId__c","tagFullyQualifiedName":"ExternalData.Visibility.Portal"} // field level
```
- Loop: objects x [Portal, Public] x (object + each field).
- Skip any triple already in the existing-assignments set.
- Duplicate POST behaviour is **unknown** (400 vs 200). Pre-diff, and also treat a duplicate error as success.
- Field lists: DMO fields from `GET data-model-objects/{name}`. For DLOs, take field names from the DLO object (check the field key in the DLO list entry; my direct-GET test showed an empty `fields` for `Knowledge_kav_Home__dll`).

### 3.3 Policy POST
Body: the Portal-tag variant, with all `id`, `createdBy`, `createdDate`, `lastModifiedBy`, `lastModifiedDate` stripped.
```
POST /services/data/v67.0/ssot/data-governance/access-policies
```
Source file: `/Users/mkohn/Desktop/claudeProjects/ITSM_Trial_Org/backups/itsmClone2-2026-11-24/access-policy-External_Auth_User-PORTAL-TAG-live.json`.

Shape after stripping:
- `label` "External Auth User", `name` `External_Auth_User`, `builderCompatible` true, `builderValidated` true.
- One rule: effect `Permit`, action `["TupleRead"]`, `ruleConsumer` `DATACLOUD`, `principalAuthenticationLevel` `AUTHENTICATED`, `principalScopeType` ANY, `resourceScopeType` ANY, `transformPrecedence` 0.
- `when.operands`: a group of `ENTITYTYPE IS OBJECT` OR `ENTITYTYPE IS FIELD`, plus a group with condition `TAG CONTAINS_ANY` reference `DataGovernanceTags.ExternalData.Visibility.Portal`, `referenceType` `STANDARD_TAG`.
- I only saw the first 90 lines of this JSON on `jq` output. **Check the remaining operands and any activation field before building the template.**
- **Activation:** the workshop says "Save and Activate". I did not find an explicit status field in the GET output. Confirm in a spike whether the POST creates an active policy or whether a separate call is needed. `itsmClone2` earlier showed the policy working immediately after the POST, which suggests it is active on create.

### 3.4 Alternatives checked and rejected
- **Metadata API / Flow:**
  - No metadata type found for DG tag assignments or access policies. Policies are not metadata, and clones don't carry them (confirmed in project lessons).
  - Even if a type existed, a deploy needs Data Cloud on, which the base lacks.
  - No standard invocable Flow action found for these. (`searching docs` only surfaced the permissions page.)
- **ConnectApi (Apex):** the documented Data 360 classes are `CdpQuery`, `CdpCalculatedInsight`, `CdpIdentityResolution`, `CdpSegment`. **None covers governance.** So no first-party Apex wrapper. Residual risk: an undocumented class. Test with `ConnectApi.` autocomplete in a clone.
- **Permissions needed by the running user** (from Data 360 governance permission docs): `Modify All Data Governance Tag Assignments` and `Modify All Data Governance Policies`. Both ship in the **Data Cloud Architect** permission set. The trial admin must be assigned it, plus **Data Cloud Admin/Data Cloud User** as needed for the Data Library. The tool must check this first and say which permission set to assign.

## 4. Auth options: how Apex (or anything in-org) can call `/ssot`

| Option | Works post-clone? | Participant effort | Verdict |
|---|---|---|---|
| A. `UserInfo.getSessionId()` in Apex/LWC/Flow | Technically callable | none | **Rejected.** Lightning sessions have no API access (docs quoted above). Also requires a Remote Site Setting for the org domain. |
| B. Named Credential + External Credential (OAuth to own org) via External Client App | Yes, after one-time setup | about 6 clicks once (below) | **Tier 2 choice.** Sanctioned by docs. Needs the domain URL edited per clone. |
| C. Visualforce page with `{!$Api.Session_ID}` | Maybe | 0 | **Spike.** VF sessions are API-enabled. Two sub-variants below. |
| D. `PageReference('/apex/X').getContent()` to scrape a VF session id, then Apex callout | Needs Remote Site Setting for the clone's domain | RSS creation = clicks, or a Metadata API call | Rejected: same per-domain problem, plus `getContent()` is blocked in some contexts (after DML, tests). |
| E. CLI script with the admin's `sf` auth | Yes | needs CLI + alias | **Tier 1.** Already proven. |
| F. Connected app with Client Credentials flow | Yes in principle | admin must create the app secret in each clone | Same click cost as B or worse. The consumer secret is per org and can't ship. |
| G. Metadata deploy from Apex to create NC/RSS | No | n/a | `Metadata.Operations.enqueueDeployment` is documented only for custom metadata. Rejected. |

### C. The Visualforce spike (worth testing first)
- Idea: a VF page "Knowledge Governance" with the Lightning-less button, and JS that calls `fetch('/services/data/v67.0/ssot/...', {headers:{Authorization:'Bearer {!$Api.Session_ID}'}})`.
- Two sub-variants:
  - **C1:** fetch to the VF host's own origin (`<domain>--c.vf.force.com/services/data/...`). Not sure the REST path is served on the VF domain.
  - **C2:** fetch to `https://<mydomain>.my.salesforce.com`. This needs CORS allowlisting of the VF origin, which is per-clone. It is scriptable by metadata (`CorsWhitelistOrigin`, per the poc-clone README) but that is not clickless.
- The "Sample Integration Link" docs say the session id is context-specific per host. Re-read `{!$Api.Session_ID}` inside the VF page; don't pass it from elsewhere.
- Also: JWT-based access tokens break `$Api.Session_ID`; the External Client App setting must be opaque (not the issue here since there's no ECA).
- If C1 works, it removes **all** setup: no NC, no ECA, no RSS, no CORS, and no 100-callout limit (the browser loops the ~300 POSTs). That is the ideal UX, so spike it before building B.
- If neither works, build B.

## 5. Tier 2 detail (B): clicks after clone

Components ship in the base and are copied into the Trialforce template. Nothing is hard-coded to a domain, except the NC URL placeholder.

One-time per clone, **about 6 clicks** (estimate; verify in a clone):
1. Setup > Named Credentials > **DC_Self** > Edit.
2. Replace the URL placeholder with `https://<this org's My Domain>.my.salesforce.com` (copy from the browser or Setup > My Domain). Save. (2 clicks plus a paste)
3. Setup > External Credentials > DC_Self_EC > Principals > **Authenticate** (user principal, "Per User" or a Named Principal).
4. Log in and **Allow** in the OAuth screen. (1 to 2 clicks)
5. Permission set `ITSM_KnowGov_Admin` assigned to the admin (see components). The principal access `<ExtCred>-<Principal>` must be in that permission set. (1 click if pre-assigned to the admin by the post-clone script)

Then: App launcher > "Knowledge Setup" > **Run** (1 click).

Open risk with B: the External Client App (ECA) that backs the OAuth flow. Its consumer key/secret and callback URL include the domain. ECAs are packageable, but I could not confirm that a **Trialforce template copy** carries a working ECA. If it doesn't, add 3-4 clicks (create ECA, copy key/secret into the External Credential).

## 6. Component list (Tier 2)

All under `force-app/main/default/` (to be drafted only after the auth spike; I did not draft source):
- Apex: `KnowGovService` (inner `Resp`; methods `precheck()`, `applyTags(batch)`, `ensurePolicy()`, `status()`), using `HttpRequest.setEndpoint('callout:DC_Self/services/data/v67.0/ssot/...')`.
- Apex: `KnowGovRunner implements Queueable, Database.AllowsCallouts`. Do ~90 callouts per job, then re-enqueue itself, persisting the work list in a custom setting or CMDT-less JSON in a custom object. ~300 POSTs means a minimum of 4 chained jobs. (100 callouts per transaction.)
- Apex: `KnowGovController` (`@AuraEnabled` `runAll()`, `getStatus()`).
- Custom object `KnowGov_Run__c` (or Platform Cache) for progress and the log shown in the UI.
- LWC `knowGovSetup`: the Run button, a prerequisite checklist with green/red marks, a live progress list, and a re-run-safe summary.
- Lightning app page + Tab "Knowledge Setup" (FlexiPage). Alternative: a Screen Flow wrapping the invocable method; fine, but progress UI is worse.
- External Credential `DC_Self_EC` + Named Credential `DC_Self` (URL placeholder).
- Permission set `ITSM_KnowGov_Admin`: Apex class access, EC principal access, tab visibility, custom object access.
- Test classes `KnowGovServiceTest` with `HttpCalloutMock`.
- **Coverage in the base (Enterprise, "production")**: feasible. 75% is reachable with `HttpCalloutMock`, since no real Data Cloud is touched. Named Credential callouts are mocked in tests. Callouts in tests need `Test.setMock`. Queueable chaining in tests is limited to one level, so keep a pure function layer that is directly tested.

## 7. Prerequisite checks (run before any POST; report each as a row in the UI)

1. Running user has `Modify All Data Governance Tag Assignments` and `Modify All Data Governance Policies` (via the Data Cloud Architect permission set).
2. Data Cloud is provisioned: `GET /ssot/data-governance/tags` returns 200, not `FUNCTIONALITY_NOT_ENABLED`.
3. Both Visibility tags exist in the tag catalogue.
4. Each of the 4 DMOs and 3 DLOs exists. Missing ones mean the Knowledge Data Library or search index isn't built yet: say "Build the Knowledge Data Library and search index first (Part B), wait for READY, then rerun."
5. Search index built for `KA_Knowledge`. Index and chunk DMOs only appear after the index is built.
6. `DataCategorySelectionCustom__dlm` exists. It may only appear after Knowledge data categories are mapped.
7. DMO field lists are non-empty (a DMO may exist before mapping completes).

## 8. Idempotency

- Page all tag assignments, then compute the missing set. POST only the missing ones. Re-run fills new fields.
- Policy: skip if `External_Auth_User` is in the list. If it is present but not active or not Portal-tag shaped, **report** instead of overwriting. (Overwrite can be a separate "repair" button.)
- Store a run id and write a log. Treat HTTP duplicate errors as success.

## 9. Risks

- **API versions:** pinned to v67.0, which worked. v68.0 is out in newer orgs; the `ssot` paths should be stable, but re-verify if the workshop moves release.
- **Field-level tags:** required (section 2). Without them the Portal-tag policy exposes objects but hides fields.
- **Provisioning timing:** Data Cloud and the index take time. DMOs may appear before the index chunk/DMOs are READY. Check status, don't just check existence.
- **Governor limits:** 100 callouts per transaction; ~300 calls total. Queueable chain, or the VF/browser path (no limit).
- **Rate and latency:** the DMO list endpoint was slow (more than 120 s with `limit=200`). Avoid listing DMOs; use direct GET by name.
- **Remote Site / CSP:** `callout:` with a Named Credential needs no Remote Site Setting. The VF path may need a CSP Trusted Site or CORS entry (C2). Not needed for C1.
- **Trialforce/ECA copy** is unverified (section 5).
- **Base org can't run it:** the code can be deployed and unit-tested there, but a real run only happens in a clone. A run in the base fails with FUNCTIONALITY_NOT_ENABLED. The prerequisite check should show that cleanly.
- **Policies aren't metadata**, so rebuilt or re-cloned orgs lose them. This is the reason the button must stay re-runnable.
- **`principalAuthenticationLevel AUTHENTICATED`** is the "Authenticated External User" level in the UI. This is what UEL users need (project lessons).
- **Tags alone aren't enough.** The policy is also required. The workshop order is tags first, then the policy.

## 10. Open questions

1. Does a VF page's `$Api.Session_ID` work for `/ssot/*` REST on the vf.force.com origin (C1)? 30-minute spike in itsmClone2 or a fresh clone.
2. Does a Trialforce template copy an External Client App with a working OAuth setup, or is it per-org?
3. Is there any hidden `ConnectApi.*` class for data governance? (Undocumented.)
4. Does the policy POST create an active policy? Is there a separate activation call? Check one single-policy GET, in a clone.
5. What does a duplicate tag-assignment POST return?
6. Does the tag-assignments GET support a server-side filter (`objectName`, `fieldName`)? My one test returned a non-envelope.
7. Why was `External_Auth_User` absent in itsmClone2 on 2026-11-24? Deleted, or was it rolled back with the index change?
8. Exact DLO field-list source for Knowledge_kav_Home__dll; the by-name GET returned `fields` empty.
9. Do DataCategory DLOs (`DataCategory_Home__dll`, etc.) need tags for non-admin visibility? The workshop doesn't list them and the policy works without them, but this wasn't tested for all UEL cases.
10. Can the workshop live with a CLI script (Tier 1) for the facilitator-led session, and drop the in-org tool entirely?

## 11. Suggested next steps

1. Write Tier 1 script `scripts/apply-knowledge-governance.sh` using the exact calls above. Run it against a clean clone (a write action, so it needs your OK). This delivers the workshop value now.
2. Run the VF spike (C1). If it works, build the VF + Apex-less tool and stop.
3. Otherwise build Tier 2 (B) and measure the real click count in a fresh clone.

## 11. Spike result (itsm_trial_clone3, 2026-11-24): all three auth paths work
- The test page was `KnowGovSpike` + `KnowGovSpikeController` (in `spike/`). The admin clicked Run tests. All three paths got HTTP 200 on `GET /ssot/data-governance/access-policies`:
  - **C1:** browser fetch to the VF host (`<domain>--c.vf.force.com/services/data/...`) with `{!$Api.Session_ID}`. **No CORS, Remote Site or credential needed.**
  - **C2:** browser fetch to the My Domain host, which also worked with no CORS entry.
  - **C3:** an Apex callout to `URL.getOrgDomainUrl()` with `UserInfo.getSessionId()` from a VF remoting context. Worked with no Remote Site Setting.
- **Decision:** build Option C1, a VF page whose JS loops the GET-diff-POST calls, so the browser does the ~300 tag POSTs and there's no Apex callout limit. Keep C3 as a fallback. Tier 2 (Named Credential) is no longer needed.
- Still to prove: POST behaviour (duplicate tag response, policy active on create). Test it end-to-end in a fresh clone from the new Trialforce ID, where no tags or policy exist yet.

## 12. Data Library API (found 2026-11-24, not yet run from VF)
- Create: `POST /services/data/v67.0/einstein/data-libraries` body `{masterLabel, developerName, description, groundingSource:{sourceType:"KNOWLEDGE", knowledgeConfig:{primaryIndexField1:"Title", primaryIndexField2:"Summary", contentFields:[...]}}}`
- Index: `POST /einstein/data-libraries/{libraryId}/indexing`; poll `GET /einstein/data-libraries/{libraryId}` until `status: READY` (5–10+ min).
- Reference: clone3 library 1JDaj00000P0Y1hGAF (READY, retriever KA_Knowledge, action Knowledge_Knowledge).
- Planned sequence: check existing → create + index → wait READY and index/chunk DMOs exist → diff + tag objects and fields → create policy if missing → checklist.
- PAUSED waiting for new Trialforce template; resume in a fresh clone.
