#!/bin/bash
# Put the Embedded Messaging component (with credential-based user verification) in the portal footer, then publish.
# Shape copied from a hand-built Builder edit on itservicecloudtrialorg5 (2026-11-25):
#   definition experience_messaging:embeddedMessaging, first child of the footer region, isExpSiteAuthMode=true.
# usage: add-embedded-messaging-footer.sh <org-alias> [--deploy] [--publish]
#   default is a validate-only (dry run). Needs: sf, jq, uuidgen. Run from anywhere.
set -euo pipefail
ORG="${1:?org alias}"; shift || true
DEPLOY=0; PUBLISH=0; for a in "$@"; do [ "$a" = --deploy ] && DEPLOY=1; [ "$a" = --publish ] && PUBLISH=1; done
q(){ sf api request rest "/services/data/v68.0/query?q=$(jq -rn --arg q "$1" '$q|@uri')" -o "$ORG" 2>/dev/null; }
INST=$(sf org display -o "$ORG" --json 2>/dev/null | jq -r .result.instanceUrl)               # https://<mydomain>.my.salesforce.com
HOST=${INST#https://}; DOM=${HOST%.my.salesforce.com}
SCRT="https://$DOM.my.salesforce-scrt.com"
# portal network = the one whose DigitalExperienceConfig is not the ESW_ messaging site and is Live; site bundle = site/<name with _>
NETS=$(q "SELECT Name,UrlPathPrefix,Status FROM Network")
PORTAL=$(echo "$NETS" | jq -r '[.records[]|select(.Name|test("^ESW_")|not)|select(.Status=="Live")][0].Name')
ESWPFX=$(echo "$NETS" | jq -r '[.records[]|select(.Name|test("^ESW_"))][0].UrlPathPrefix')
ESWPFX=${ESWPFX%vforcesite}
CHAN=$(q "SELECT DeveloperName FROM MessagingChannel WHERE MessageType='EmbeddedMessaging' LIMIT 1" | jq -r '.records[0].DeveloperName // empty')
[ -n "$CHAN" ] || CHAN=$(q "SELECT DeveloperName FROM MessagingChannel LIMIT 1" | jq -r '.records[0].DeveloperName')
SITEENDPOINT="https://$DOM.my.site.com/$ESWPFX"
BUNDLE=$(sf org list metadata -m DigitalExperienceBundle -o "$ORG" --json 2>/dev/null | jq -r --arg p "$(echo "$PORTAL" | tr ' ' '_')" '[.result[].fullName|select(startswith("site/"+$p))][0]')
echo "portal=$PORTAL bundle=$BUNDLE channel=$CHAN scrt=$SCRT siteEndpoint=$SITEENDPOINT"
W=$(mktemp -d /tmp/emfooter.XXXX); cd "$W"; sf project generate -n p >/dev/null 2>&1; cd p
sf project retrieve start -o "$ORG" -m "DigitalExperienceBundle:$BUNDLE" --api-version 68.0 >/dev/null 2>&1
F=$(fd -t f content.json force-app/main/default/digitalExperiences/"$BUNDLE"/sfdc_cms__themeLayout/scopedHeaderAndFooter)
ID=$(uuidgen | tr A-Z a-z)
jq --arg id "$ID" --arg chan "$CHAN" --arg scrt "$SCRT" --arg ep "$SITEENDPOINT" '
 def comp: {attributes:{clientVersion:"WebV1",deploymentName:$chan,hideChatButtonOnLoad:"Default",isExpSiteAuthMode:true,mobileDeploymentName:"",scrtUrl:$scrt,siteEndpoint:$ep},definition:"experience_messaging:embeddedMessaging",id:$id,type:"component"};
 walk(if type=="object" and .type?=="region" and .name?=="footer"
      then .children=([comp]+[.children[]|select(.definition!="experience_messaging:embeddedMessaging" and .definition!="embeddedMessaging:container")]) else . end)' "$F" > "$F.new" && mv "$F.new" "$F"
if [ $DEPLOY = 1 ]; then sf project deploy start -o "$ORG" -m "DigitalExperienceBundle:$BUNDLE" --wait 20; else sf project deploy start --dry-run -o "$ORG" -m "DigitalExperienceBundle:$BUNDLE" --wait 20; fi
if [ $PUBLISH = 1 ]; then NID=$(sf api request rest /services/data/v68.0/connect/communities -o "$ORG" 2>/dev/null | jq -r --arg n "$PORTAL" '.communities[]|select(.name==$n)|.id'); sf api request rest "/services/data/v68.0/connect/communities/$NID/publish" -o "$ORG" -X POST -b '{}'; fi
