public without sharing class LeadScoreController {

    public static Lead_Lifecycle_Integration_Manager__c getLifecycleSettings() {
        Lead_Lifecycle_Integration_Manager__c setting = [
            SELECT Id, Email_Sentiments_Insights_Source__c
            FROM Lead_Lifecycle_Integration_Manager__c
            WHERE SetupOwnerId = :UserInfo.getOrganizationId()
            LIMIT 1
        ];

        return setting;
    }

    @AuraEnabled(cacheable=true)
    public static Map<String, Decimal> getLeadScoreRules() {
        Map<String, Decimal> ruleWeights = new Map<String, Decimal>();

        for (Lead_Scoring_Rule__c rule : [
            SELECT Name, Score_Weight__c
            FROM Lead_Scoring_Rule__c
            WHERE Name IN ('Email Positive Reply', 'Email Negative Reply', 'Link Clicked', 'Data Quality', 'Email Open')
        ]) {
            ruleWeights.put(rule.Name, rule.Score_Weight__c);
        }

        return ruleWeights;
    }

    @AuraEnabled(cacheable=false)
    public static String getLeadScoreFromAgent(String leadId) {
        if (String.isBlank(leadId)) {
            throw new AuraHandledException('leadId is required');
        }

        Lead lead = [SELECT Id, Email FROM Lead Where Id =: leadId LIMIT 1];

        if(String.isBlank(lead.Email)){
            return null;
        }

        List<EmailMessage> ems = [
            SELECT Id, CreatedDate, Subject, MessageDate, FromAddress, ToAddress, Incoming, HtmlBody, TextBody
            FROM EmailMessage
            WHERE (FromAddress =: lead.Email OR ToAddress =: lead.Email)
            ORDER BY CreatedDate DESC
        ];

        if(ems.isEmpty()){
            return null;
        }

        Lead_Lifecycle_Integration_Manager__c setting = getLifecycleSettings();
        if (setting == null || String.isBlank(setting.Email_Sentiments_Insights_Source__c)) {
            throw new AuraHandledException('No settings found for Email Sentiments Insights Source.');
        }

        String source = setting.Email_Sentiments_Insights_Source__c;

        // Route based on Source
        if (source == 'Salesforce AI') {
            System.debug('inside salesforce ai condition of lead scoring->>' + source);
            return sfAiLeadScoring(ems, leadId);
        }
        else if (source == 'Appsavio LLM') {
            return doCustomLLMCallout(ems, leadId);
        }
        // else if (source == 'Appsavio LLM Mock') {
        //     return doLLMCallout(ems);
        // }

        return '';
    }

    public static String sfAiLeadScoring(List<EmailMessage> ems, String leadId){
        System.debug('inside sf ai lead scoring method->>>');

        String emailJson = formatEmailMessages(ems);
        System.debug('email Json->>>' + emailJson);

        ConnectApi.EinsteinPromptTemplateGenerationsInput genIn =
            new ConnectApi.EinsteinPromptTemplateGenerationsInput();

        Map<String, ConnectApi.WrappedValue> inputParams = new Map<String, ConnectApi.WrappedValue>();
        ConnectApi.WrappedValue v = new ConnectApi.WrappedValue();
        v.value = emailJson;
        inputParams.put('Input:Email_JSON', v);

        genIn.inputParams = inputParams;
        genIn.isPreview = false;
        genIn.additionalConfig = new ConnectApi.EinsteinLlmAdditionalConfigInput();
        genIn.additionalConfig.numGenerations = 1;

        try {
            ConnectApi.EinsteinPromptTemplateGenerationsRepresentation out =
                ConnectApi.EinsteinLLM.generateMessagesForPromptTemplate(
                    'Lead_Scoring_Template',
                    genIn
                );

            String jsonResponse = out.generations[0].text;
            System.debug('lead score response->>' + jsonResponse);

            upsertLeadInsight(leadId, jsonResponse);

            return (out.generations != null && !out.generations.isEmpty())
                ? (out.generations[0].text != null ? out.generations[0].text : '')
                : '';
        } catch (Exception ex) {
            System.debug('Prompt Template invoke failed: ' + ex.getMessage());
            return '';
        }

    }

    public static void upsertLeadInsight(String leadId, String jsonResponse){
        List<Lead_Agent_Insight__c> existingInsights = [
                SELECT Id, LeadScoreInsights__c
                FROM Lead_Agent_Insight__c
                WHERE Lead__c = :leadId
                LIMIT 1
            ];

            if(!existingInsights.isEmpty()){
                Lead_Agent_Insight__c insight = existingInsights[0];
                insight.LeadScoreInsights__c = jsonResponse;
                update insight;
            }else{
                Lead_Agent_Insight__c newInsight = new Lead_Agent_Insight__c();
                newInsight.LeadScoreInsights__c = jsonResponse;
                newInsight.Lead__c = leadId;
                insert newInsight;
            }
    }

    public static String formatEmailMessages(List<EmailMessage> ems) {
        List<Map<String, Object>> formattedEmails = new List<Map<String, Object>>();

        for (EmailMessage em : ems) {
            Map<String, Object> emailMap = new Map<String, Object>();

            emailMap.put('emailDateTime', em.CreatedDate);

            emailMap.put('role', em.Incoming ? 'Customer' : 'SDR');

            String body = (em.TextBody != null && em.TextBody.trim().length() > 0)
                ? em.TextBody
                : stripHtml(em.HtmlBody);
            emailMap.put('emailBody', body != null ? body : '');

            formattedEmails.add(emailMap);
        }

        return JSON.serialize(formattedEmails);
    }

    public static String doCustomLLMCallout(List<EmailMessage> ems, String leadId){
        try {
            String bodyInput = formatEmailMessages(ems);
            System.debug('bodyInput->>>' + bodyInput);
            String output = '{ "negative_score": 0, "positive_score": 8, "suggested_actions": [ "Schedule a meeting", "Follow up email" ], "summary": [ "- Interests:", "  - Ryan is interested in AI tools related to his work, but skeptical from previous experiences.", "- Objections:", "  - Ryan has not seen much success with past AI tools, needs proof of concept.", "- Timeline:", "  - September 9, 2025: SDR emails Ryan.", "  - September 9, 2025: Ryan requests a case study, interested if shown data workflows.", "  - September 9, 2025: SDR proposes a live example from Ryan\'s CRM.", "  - September 9, 2025: Ryan agrees to a call on Thursday or Friday.", "  - September 10, 2025: SDR sends a custom proposal and a sandbox trial.", "  - September 11, 2025: Ryan accepts the sandbox with a full package plan for after successful trial.", "- Next Steps:", "  - Schedule a meeting — Ryan agreed to a call for a live example.", "  - Follow up email — Alex will send the custom proposal and outline sandbox details.", "  - Schedule a meeting — upon success of the sandbox trial, full package conversation for potential implementation.", "- Overall Sentiments:", "  - Start with skepticism, interest in a case study.", "  - Positive sentiment leans toward keenness on AI for retail, open to seeing live example." ] }';
            HttpRequest req = new HttpRequest();
            req.setEndpoint('https://afllc.onrender.com/email-summary'); // Named Credential recommended
            req.setMethod('POST');
            req.setHeader('Content-Type', 'application/text');
            req.setTimeout(120000);
            req.setBody(bodyInput);

            Http http = new Http();
            HttpResponse res = http.send(req);
            upsertLeadInsight(leadId, output);

            // EmailSummaryResponse parsedResponse;

            // if (res.getStatusCode() == 200) {
            //     // Parse JSON into wrapper
            //      parsedResponse =
            //         (EmailSummaryResponse) JSON.deserialize(res.getBody(), EmailSummaryResponse.class);
            //     return res.getBody();
            // } else {
            //     throw new CalloutException('Error from service: ' + res.getStatus() + ' - ' + res.getBody());
            // }

            return output;
        } catch (Exception e) {
            throw new AuraHandledException('Callout failed: ' + e.getMessage());
        }
    }

    private static String stripHtml(String html) {
        if (String.isBlank(html)) return null;
        String h = html.replaceAll('(?s)<script.*?>.*?</script>', '');
        h = h.replaceAll('(?s)<style.*?>.*?</style>', '');
        h = h.replaceAll('<[^>]+>', ' ');
        h = h.replaceAll('&nbsp;', ' ');
        h = h.replaceAll('&amp;', '&').replaceAll('&lt;', '<').replaceAll('&gt;', '>');
        return h.replaceAll('\\s+', ' ').trim();
    }

    @AuraEnabled(cacheable=true)
    public static EmailMessageStatus getLastEmailOpenedStatus(String leadId) {
        if (String.isBlank(leadId)) {
            throw new AuraHandledException('Lead Id is required');
        }

        EmailMessageStatus ems = new EmailMessageStatus();
        ems.isOpened = false;
        ems.linkClicked = false;

        Lead leadRec = [
            SELECT Id, Email
            FROM Lead
            WHERE Id = :leadId
            LIMIT 1
        ];

        List<EmailMessage> emList = [
            SELECT Id, IsOpened, Incoming, FromAddress, ToAddress, Link_Clicked__c, MessageDate
            FROM EmailMessage
            WHERE ToAddress LIKE :('%' + leadRec.Email + '%')
            AND Incoming = false
            ORDER BY MessageDate DESC LIMIT 1
        ];

        if (emList.isEmpty()) {
            ems.isOpened = false;
            ems.linkClicked = false;
            return ems;
        }

        List<String> toList = emList[0].ToAddress.split(';');
        String firstEmail = toList[0].trim();

        if (firstEmail.equalsIgnoreCase(leadRec.Email)) {
            ems.isOpened = emList[0].IsOpened;
        }
        if(emList[0].Link_Clicked__c) {
            ems.linkClicked = emList[0].Link_Clicked__c;
        }

        return ems;
    }

    @AuraEnabled(cacheable=true)
    public static String getStoredLeadInsight(String leadId) {
        System.debug('Lead Id - ' + leadId);
        List<Lead_Agent_Insight__c> insights = [
            SELECT LeadScoreInsights__c
            FROM Lead_Agent_Insight__c
            WHERE Lead__c = :leadId
            LIMIT 1
        ];

        System.debug('Insights: ' + insights);

        if (!insights.isEmpty() && String.isNotBlank(insights[0].LeadScoreInsights__c)) {
            return insights[0].LeadScoreInsights__c;
        }

        return null;
    }

    @AuraEnabled(cacheable=true)
    public static Map<String, Integer> getLeadScoreAveragesByConversionStatus() {
        AggregateResult convertedResult = [
            SELECT AVG(Lead_Score__c) avgScore
            FROM Lead
            WHERE IsConverted = true
            AND Lead_Score__c != null
            AND Company = 'Test Company'

        ];

        AggregateResult nonConvertedResult = [
            SELECT AVG(Lead_Score__c) avgScore
            FROM Lead
            WHERE IsConverted = false
            AND Lead_Score__c != null
            AND Company = 'Test Company'
        ];

        Decimal avgConvertedDecimal = (Decimal)convertedResult.get('avgScore');
        Decimal avgNonConvertedDecimal = (Decimal)nonConvertedResult.get('avgScore');

        Integer avgConverted = avgConvertedDecimal != null ? Integer.valueOf(Math.round(avgConvertedDecimal)) : 0;
        Integer avgNonConverted = avgNonConvertedDecimal != null ? Integer.valueOf(Math.round(avgNonConvertedDecimal)) : 0;

        System.debug('avg converted->>' + avgConverted);
        System.debug('avg non converted->>' + avgNonConverted);

        return new Map<String, Integer>{
            'convertedAvg' => avgConverted,
            'nonConvertedAvg' => avgNonConverted
        };
    }

    @AuraEnabled(cacheable=true)
    public static Boolean canUserQualifyLead() {
        User u = [
            SELECT Id, Profile.Name,
                (SELECT PermissionSet.Name FROM PermissionSetAssignments)
            FROM User WHERE Id = :UserInfo.getUserId()
            LIMIT 1
        ];

        Set<String> allowedProfiles = new Set<String>{ 'System Administrator', 'SDR Agent' };
        Set<String> allowedPermSets = new Set<String>{ 'SDR_Users', 'SDR_Agent', 'Lead_Qualification_Admin' };

        if (allowedProfiles.contains(u.Profile.Name)) return true;
        for (PermissionSetAssignment psa : u.PermissionSetAssignments) {
            if (allowedPermSets.contains(psa.PermissionSet.Name)) return true;
        }
        return false;
    }

    @AuraEnabled
    public static void qualifyLead(Id leadId) {
        Lead l = [SELECT Id, Status FROM Lead WHERE Id = :leadId LIMIT 1];
        l.Status = 'Qualified';
        update l;
    }

    @AuraEnabled(cacheable=true)
    public static LeadEngagementCounts getLeadEngagementCounts(String leadId) {
        if (leadId == null) {
            throw new AuraHandledException('leadId is required');
        }

        Date today = Date.today();
        Date startDate = today.addDays(-30);

        List<AggregateResult> groupedResults = [
            SELECT Engagement_Type__c type, COUNT(Id) total
            FROM Engagement_Interaction__c
            WHERE Lead__c = :leadId AND CreatedDate >= :startDate
            GROUP BY Engagement_Type__c
        ];

        LeadEngagementCounts lec = new LeadEngagementCounts();

        for (AggregateResult ar : groupedResults) {
            String type = (String)ar.get('type');
            Integer count = (Integer)ar.get('total');
            if (type == 'Webinar attended') {
                lec.webinarAttendedCount = count;
            } else if (type == 'Blog visited') {
                lec.blogVisitedCount = count;
            } else if (type == 'Link clicked') {
                lec.linkClickedCount = count;
            }
        }
        return lec;


        //return resultMap;
    }

    public class LeadEngagementCounts {
        @AuraEnabled
        public Integer webinarAttendedCount;
        @AuraEnabled
        public Integer blogVisitedCount;
        @AuraEnabled
        public Integer linkClickedCount;

        public LeadEngagementCounts() {
            webinarAttendedCount = 0;
            blogVisitedCount = 0;
            linkClickedCount = 0;
        }
    }

    public class EmailMessageStatus {
        @AuraEnabled
        public Boolean isOpened {get;set;}
        @AuraEnabled
        public Boolean linkClicked {get;set;}
    }


}