public with sharing class DataQualityController {
    @AuraEnabled(cacheable=true)
    public static Data_Quality_Field__c getDataQualityByField(String fieldName) {
        return [
            SELECT Id, Name
            FROM Data_Quality_Field__c
            WHERE Name = :fieldName
            LIMIT 1
        ];
    }

    @AuraEnabled
    public static string findLead(string leadId){
        string insights;
        try {
            if(String.isBlank(LeadId)){
                return insights;
            }
        List<Lead_Agent_Insight__c> results = [SELECT Id, DataQualityInsights__c, Lead_Life_Cycle_Setting__c FROM Lead_Agent_Insight__c WHERE Lead__c = :leadId ORDER BY CreatedDate DESC LIMIT 1 ];

        if (!results.isEmpty()) {
            insights = results[0].DataQualityInsights__c;
        }
            return insights;
        } catch (Exception e) {
            throw new AuraHandledException(e.getMessage());
        }
    }

    @AuraEnabled
    public static void updateDataQualityInsight(String leadId, String insightJson, String setting) {
        List<Lead_Agent_Insight__c> insights = [
            SELECT Id, DataQualityInsights__c
            FROM Lead_Agent_Insight__c
            WHERE Lead__c = :leadId
            LIMIT 1
        ];

        if (!insights.isEmpty()) {
            Lead_Agent_Insight__c insight = insights[0];
            insight.DataQualityInsights__c = insightJson;
            insight.Lead_Life_Cycle_Setting__c = setting;

            update insight;
        } else {
            throw new AuraHandledException('No related Lead Agent Insight found.');
        }
    }

    @AuraEnabled
    public static void createDataQualityInsight(String leadId, String insightJson, String setting) {
         List<Lead_Agent_Insight__c> insights = [
            SELECT Id, DataQualityInsights__c, Lead_Life_Cycle_Setting__c
            FROM Lead_Agent_Insight__c
            WHERE Lead__c = :leadId
            LIMIT 1
        ];
        if (!insights.isEmpty()) {
            Lead_Agent_Insight__c existing = insights[0];

            Boolean jsonChanged = existing.DataQualityInsights__c != insightJson;
            Boolean settingChanged = existing.Lead_Life_Cycle_Setting__c != setting;

            if (jsonChanged || settingChanged) {
                existing.DataQualityInsights__c = insightJson;
                existing.Lead_Life_Cycle_Setting__c = setting;
                update existing;
            }
            return;
        }
        Lead_Agent_Insight__c insight = new Lead_Agent_Insight__c();
        insight.Lead__c = leadId;
        insight.DataQualityInsights__c = insightJson;
        insight.Lead_Life_Cycle_Setting__c = setting;

        insert insight;
    }

    @AuraEnabled
    public static Lead getLeadInfo(Id leadId) {
        Lead leadRec = [SELECT Id, Status, Data_Quality_Score__c FROM Lead WHERE Id = :leadId LIMIT 1];
        return leadRec;
    }

    @AuraEnabled(cacheable=true)
    public static Lead_Lifecycle_Integration_Manager__c getLifecycleSettings() {
        List<Lead_Lifecycle_Integration_Manager__c> settings = [
            SELECT Id, Data_Quality_Insights_Source__c, Email_Sentiments_Insights_Source__c
            FROM Lead_Lifecycle_Integration_Manager__c WHERE SetupOwnerId = :UserInfo.getOrganizationId()
            LIMIT 1
        ];
        return settings.isEmpty() ? null : settings[0];
    }

    @AuraEnabled
    public static String fetchDataQualityInsights(Id leadId) {
        Lead leadRec = [
            SELECT Id, FirstName, LastName, Company, Email, Phone, Street, City, State, Country, PostalCode, Industry, Website
            FROM Lead
            WHERE Id = :leadId
            LIMIT 1
        ];

        /*String prompt = 'Company: ' + (String.isBlank(leadRec.Company) ? '' : leadRec.Company) + ', '
        + 'Email: ' + (String.isBlank(leadRec.Email) ? '' : leadRec.Email) + ', '
        + 'FirstName: ' + (String.isBlank(leadRec.FirstName) ? '' : leadRec.FirstName) + ', '
        + 'ZipCode: ' + (String.isBlank(leadRec.PostalCode) ? '' : leadRec.PostalCode) + ', '
        + 'City: ' + (String.isBlank(leadRec.City) ? '' : leadRec.City) + ', '
        + 'Industry: ' + (String.isBlank(leadRec.Industry) ? '' : leadRec.Industry) + ', '
        + 'State: ' + (String.isBlank(leadRec.State) ? '' : leadRec.State) + ', '
        + 'Phone: ' + (String.isBlank(leadRec.Phone) ? '' : leadRec.Phone) + ', '
        + 'WebSite: ' + (String.isBlank(leadRec.Website) ? '' : leadRec.Website) + ', '
        + 'Country: ' + (String.isBlank(leadRec.Country) ? '' : leadRec.Country) + ', '
        + 'Street: ' + (String.isBlank(leadRec.Street) ? '' : leadRec.Street) + ', '
        + 'LastName: ' + (String.isBlank(leadRec.LastName) ? '' : leadRec.LastName);*/

        Map<String, String> leadJson = new Map<String, String>{
            'Company'   => String.isBlank(leadRec.Company)   ? '' : leadRec.Company,
            'Email'     => String.isBlank(leadRec.Email)     ? '' : leadRec.Email,
            'FirstName' => String.isBlank(leadRec.FirstName) ? '' : leadRec.FirstName,
            'ZipCode'   => String.isBlank(leadRec.PostalCode)? '' : leadRec.PostalCode,
            'City'      => String.isBlank(leadRec.City)      ? '' : leadRec.City,
            'Industry'  => String.isBlank(leadRec.Industry)  ? '' : leadRec.Industry,
            'State'     => String.isBlank(leadRec.State)     ? '' : leadRec.State,
            'Phone'     => String.isBlank(leadRec.Phone)     ? '' : leadRec.Phone,
            'WebSite'   => String.isBlank(leadRec.Website)   ? '' : leadRec.Website,
            'Country'   => String.isBlank(leadRec.Country)   ? '' : leadRec.Country,
            'Street'    => String.isBlank(leadRec.Street)    ? '' : leadRec.Street,
            'LastName'  => String.isBlank(leadRec.LastName)  ? '' : leadRec.LastName
        };

        String prompt = JSON.serialize(leadJson);

        // String payload = JSON.serialize(
        //      new Map<String, Object>{
        //          'input' => prompt
        //      }
        // );
        //String payload = '{"name":"Ayush","role":"admin"}';

        // Fetch custom setting
        Lead_Lifecycle_Integration_Manager__c setting = getLifecycleSettings();

        if (setting == null || String.isBlank(setting.Data_Quality_Insights_Source__c)) {
            throw new AuraHandledException('No settings found for Data Quality Insights Source.');
        }

        String source = setting.Data_Quality_Insights_Source__c;

        // Route based on Source
        if (source == 'Salesforce AI') {
            return 'Call Agent';
        }
        else if (source == 'Appsavio LLM') {
            return doLLMCallout('callout:CustomLLM/validate-salesforce-data', prompt);
        }
        else if (source == 'Appsavio LLM Mock') {
            return doLLMCallout('callout:CustomLLM/mock-validation', prompt);
        }

        return 'Unsupported Source';
    }

    private static String doLLMCallout(String endpoint, String payload) {
        Blob data = Blob.valueOf(payload);

        Blob signatureB = Crypto.signWithCertificate('RSA-SHA256', data, 'Custom_LLM_Certificate');
        String signature = EncodingUtil.base64Encode(signatureB);

        HttpRequest req = new HttpRequest();
        req.setEndpoint(endpoint);
        req.setHeader('Content-Type', 'application/json');
        //req.setHeader('X-Signature', signature);
        req.setBody(payload);
        req.setTimeout(120000);

        if (endpoint.endsWith('/mock-validation')) {
            req.setMethod('POST');
        } else {
            req.setMethod('POST');
        }

        Http http = new Http();
        HttpResponse res = http.send(req);

        if (res.getStatusCode() != 200) {
            throw new AuraHandledException(
                'Callout failed [' + res.getStatusCode() + ']: ' + res.getBody()
            );
        }
        return res.getBody();

    }
}