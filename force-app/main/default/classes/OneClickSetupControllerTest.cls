@IsTest
private class OneClickSetupControllerTest {
    @IsTest static void orgDomainIsReturned() {
        System.assert(new OneClickSetupController().getOrgDomain().startsWith('https://'));
    }
    @IsTest static void findsKnowledgeObjectName() {
        System.assertEquals('Knowledge__kav', OneClickSetupController.knowledgeObjectName(new Set<String>{'account', 'knowledge__kav'}));
        System.assertEquals('foo__kav', OneClickSetupController.knowledgeObjectName(new Set<String>{'account', 'foo__kav'}));
        System.assertEquals(null, OneClickSetupController.knowledgeObjectName(new Set<String>{'account'}));
    }
    @IsTest static void contentFieldsSkipTitleSummaryAndNonText() {
        Map<String, Schema.SObjectField> f = Schema.SObjectType.Account.fields.getMap(); // stand-in object
        List<String> out = OneClickSetupController.contentFieldsFrom(f);
        System.assert(!out.isEmpty());
        for (String n : out) { System.assertNotEquals('Name', n); System.assertNotEquals('Id', n); }
    }
    @IsTest static void currentUserIdIsReturned() {
        System.assertEquals(UserInfo.getUserId(), OneClickSetupController.currentUserId());
    }
    @IsTest static void remoteContentFieldsDoesNotThrow() {
        System.assertNotEquals(null, OneClickSetupController.contentFields());
    }
    @IsTest static void apexCallRejectsOtherPaths() {
        System.assert(OneClickSetupController.apexCall('GET', 'https://evil.example', null).startsWith('400'));
    }
    @IsTest static void apexCallSendsRestRequest() {
        Test.setMock(HttpCalloutMock.class, new Mock());
        System.assertEquals('200 {"ok":true}', OneClickSetupController.apexCall('GET', '/services/data/v67.0/ssot/data-spaces', null));
    }
    @IsTest static void metadataSoapRejectsOtherOperations() {
        System.assertEquals('ERROR: operation not allowed', OneClickSetupController.metadataSoap('<m:deleteMetadata/>'));
        System.assertEquals('ERROR: operation not allowed', OneClickSetupController.metadataSoap(null));
    }
    @IsTest static void metadataSoapAllowsDeployOperations() {
        Test.setMock(HttpCalloutMock.class, new Mock());
        System.assertEquals('{"ok":true}', OneClickSetupController.metadataSoap('<m:deploy><m:ZipFile>AAAA</m:ZipFile></m:deploy>'));
        System.assertEquals('{"ok":true}', OneClickSetupController.metadataSoap('<m:checkDeployStatus><m:asyncProcessId>0Af</m:asyncProcessId></m:checkDeployStatus>'));
    }
    @IsTest static void metadataSoapSendsAllowedOperation() {
        Test.setMock(HttpCalloutMock.class, new Mock());
        System.assertEquals('{"ok":true}', OneClickSetupController.metadataSoap('<m:readMetadata><m:type>IncidentMgmtSettings</m:type><m:fullNames>IncidentMgmt</m:fullNames></m:readMetadata>'));
    }
    @IsTest static void lastRunsIsEmptyBeforeAnyRun() {
        System.assertEquals(0, OneClickSetupController.lastRuns().size());
    }
    @IsTest static void recordRunStoresAndUpdatesOneRowPerKey() {
        System.assertEquals('ok', OneClickSetupController.recordRun('setup', 'Stopped', 'Step 4 failed'));
        System.assertEquals('ok', OneClickSetupController.recordRun('setup', 'Completed', null));
        System.assertEquals('ok', OneClickSetupController.recordRun('catalog', 'Completed', 'x'));
        List<Map<String, Object>> runs = OneClickSetupController.lastRuns();
        System.assertEquals(2, runs.size());
        for (Map<String, Object> r : runs) {
            System.assertEquals('Completed', r.get('result'));
            System.assertNotEquals(null, r.get('at'));
            if (r.get('key') == 'setup') { System.assertEquals(null, r.get('detail')); }
        }
    }
    @IsTest static void recordRunRejectsUnknownKey() {
        System.assertEquals('ERROR: unknown key', OneClickSetupController.recordRun('bogus', 'Completed', null));
        System.assertEquals('ERROR: unknown key', OneClickSetupController.recordRun(null, 'Completed', null));
        System.assertEquals(0, OneClickSetupController.lastRuns().size());
    }
    @IsTest static void recordRunClipsLongText() {
        System.assertEquals('ok', OneClickSetupController.recordRun('go', 'x'.repeat(100), 'y'.repeat(500)));
        Map<String, Object> r = OneClickSetupController.lastRuns()[0];
        System.assertEquals(40, ((String) r.get('result')).length());
        System.assertEquals(255, ((String) r.get('detail')).length());
    }
    class Mock implements HttpCalloutMock {
        public HttpResponse respond(HttpRequest r) {
            HttpResponse res = new HttpResponse(); res.setStatusCode(200); res.setBody('{"ok":true}'); return res;
        }
    }
}
