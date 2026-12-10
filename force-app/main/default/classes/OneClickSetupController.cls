public with sharing class OneClickSetupController {
    // Fields never offered to the Data Library as content (system / identity fields).
    @TestVisible static final Set<String> SKIP = new Set<String>{
        'title', 'summary', 'id', 'name', 'ownerid', 'recordtypeid', 'language', 'urlname_unused'
    };

    @RemoteAction
    public static String currentUserId() { return UserInfo.getUserId(); }

    public String getOrgDomain() { return URL.getOrgDomainUrl().toExternalForm(); }

    // Knowledge object API name (Lightning Knowledge usually Knowledge__kav).
    @TestVisible static String knowledgeObjectName(Set<String> allNames) {
        if (allNames.contains('knowledge__kav')) { return 'Knowledge__kav'; }
        for (String n : allNames) { if (n.endsWith('__kav')) { return n; } }
        return null;
    }

    // Pure function so it can be unit tested: text-like fields, minus Title/Summary and system fields.
    @TestVisible static List<String> contentFieldsFrom(Map<String, Schema.SObjectField> fields) {
        List<String> out = new List<String>();
        for (String key : fields.keySet()) {
            Schema.DescribeFieldResult d = fields.get(key).getDescribe();
            Schema.DisplayType t = d.getType();
            Boolean textLike = t == Schema.DisplayType.STRING || t == Schema.DisplayType.TEXTAREA || t == Schema.DisplayType.URL;
            if (textLike && !SKIP.contains(key) && !d.isNamePointing() && d.isAccessible()) { out.add(d.getName()); }
        }
        out.sort();
        return out;
    }

    @RemoteAction
    public static List<String> contentFields() {
        Map<String, Schema.SObjectType> gd = Schema.getGlobalDescribe();
        String obj = knowledgeObjectName(gd.keySet());
        if (obj == null) { return new List<String>(); }
        return contentFieldsFrom(gd.get(obj.toLowerCase()).getDescribe().fields.getMap());
    }

    // Fallback path if browser fetch to the My Domain is blocked: same-org REST call with the VF session.
    // Metadata API (SOAP) cannot be called cross-origin from the browser, so the page sends it through here.
    // Only read/update/deploy/checkDeployStatus operations are allowed. Returns the raw SOAP response body.
    @RemoteAction
    public static String metadataSoap(String bodyXml) {
        if (bodyXml == null || !(bodyXml.startsWith('<m:readMetadata>') || bodyXml.startsWith('<m:updateMetadata>')
                || bodyXml.startsWith('<m:deploy>') || bodyXml.startsWith('<m:checkDeployStatus>'))) {
            return 'ERROR: operation not allowed';
        }
        String env = '<?xml version="1.0" encoding="UTF-8"?><env:Envelope xmlns:env="http://schemas.xmlsoap.org/soap/envelope/" '
            + 'xmlns:m="http://soap.sforce.com/2006/04/metadata" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">'
            + '<env:Header><m:SessionHeader><m:sessionId>' + UserInfo.getSessionId() + '</m:sessionId></m:SessionHeader></env:Header>'
            + '<env:Body>' + bodyXml + '</env:Body></env:Envelope>';
        HttpRequest req = new HttpRequest();
        req.setEndpoint(URL.getOrgDomainUrl().toExternalForm() + '/services/Soap/m/68.0');
        req.setMethod('POST');
        req.setHeader('Content-Type', 'text/xml; charset=UTF-8');
        req.setHeader('SOAPAction', '""');
        req.setTimeout(120000);
        req.setBody(env);
        try {
            return new Http().send(req).getBody();
        } catch (Exception e) {
            return 'ERROR: ' + e.getTypeName() + ': ' + e.getMessage();
        }
    }

    @RemoteAction
    public static String apexCall(String method, String path, String body) {
        if (path == null || !path.startsWith('/services/data/')) { return '400 path not allowed'; }
        HttpRequest req = new HttpRequest();
        req.setEndpoint(URL.getOrgDomainUrl().toExternalForm() + path);
        req.setMethod(method);
        req.setHeader('Authorization', 'Bearer ' + UserInfo.getSessionId());
        req.setHeader('Content-Type', 'application/json');
        req.setTimeout(60000);
        if (String.isNotBlank(body)) { req.setBody(body); }
        try {
            HttpResponse res = new Http().send(req);
            return res.getStatusCode() + ' ' + res.getBody();
        } catch (Exception e) {
            return '0 EXCEPTION ' + e.getTypeName() + ': ' + e.getMessage();
        }
    }
}
