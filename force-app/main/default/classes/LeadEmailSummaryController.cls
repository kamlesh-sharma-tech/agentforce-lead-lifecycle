/**
* @File Name : LeadEmailSummaryController.cls
* @Description :
* @Author : Kamlesh Sharma
* @Last Modified By :
* @Last Modified On : September 2, 2025
* @Modification Log :
*==============================================================================
* Ver | Date | Author | Modification
*==============================================================================
* 1.0 | September 2, 2025 |   | Initial Version
**/

public class LeadEmailSummaryController {
   
    public static Lead_Lifecycle_Integration_Manager__c getLifecycleSettings() {
        Lead_Lifecycle_Integration_Manager__c setting = [
            SELECT Id, Email_Summary_Insights_Source__c
            FROM Lead_Lifecycle_Integration_Manager__c
            WHERE SetupOwnerId = :UserInfo.getOrganizationId()
            LIMIT 1
        ];
        return setting;
    }

    private static List<Map<String, String>> getSummaryActions() {
        List<Map<String, String>> actionsList = new List<Map<String, String>>();
        for (Summary_Action__mdt action : [
            SELECT MasterLabel, Description__c 
            FROM Summary_Action__mdt
        ]) {
            Map<String, String> row = new Map<String, String>();
            row.put('label', action.MasterLabel);
            row.put('description', action.Description__c);
            actionsList.add(row);
        }
        return actionsList;
    }

    @AuraEnabled(cacheable=false)
    public static String getEmailSummary(String leadId) {
        if (leadId == null) {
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
            ORDER BY CreatedDate ASC
        ];

        if(ems.isEmpty()){
            return null;
        }

        // Fetch custom setting
        Lead_Lifecycle_Integration_Manager__c setting = getLifecycleSettings();

        if (setting == null || String.isBlank(setting.Email_Summary_Insights_Source__c)) {
            throw new AuraHandledException('No settings found for Email Summary Insights Source.');
        }

        String source = setting.Email_Summary_Insights_Source__c;

        // Route based on Source
        if (source == 'Salesforce AI') {
            return sfAiSummary(ems, leadId);
        }
        else if (source == 'Appsavio LLM') {
            System.debug('do custom llm->>>');
            return doCustomLLMCallout(ems, leadId);
        }
        // else if (source == 'Appsavio LLM Mock') {
        //     return doLLMCalloutMock(ems);
        // }

        return '';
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

    // Wrapper class for response
    public class EmailSummaryResponse {
        @AuraEnabled public Integer negative_score { get; set; }
        @AuraEnabled public Integer positive_score { get; set; }
        @AuraEnabled public List<String> suggested_actions { get; set; }
        @AuraEnabled public List<String> summary { get; set; }
    }

    private static String doCustomLLMCallout(List<EmailMessage> ems, String leadId){
        try {
            String bodyInput = formatEmailMessages(ems);
            // String output = '{ "negative_score": 0, "positive_score": 8, "suggested_actions": [ "Schedule a meeting", "Follow up email" ], "summary": [ "- Interests:", "  - Ryan is interested in AI tools related to his work, but skeptical from previous experiences.", "- Objections:", "  - Ryan has not seen much success with past AI tools, needs proof of concept.", "- Timeline:", "  - September 9, 2025: SDR emails Ryan.", "  - September 9, 2025: Ryan requests a case study, interested if shown data workflows.", "  - September 9, 2025: SDR proposes a live example from Ryan\'s CRM.", "  - September 9, 2025: Ryan agrees to a call on Thursday or Friday.", "  - September 10, 2025: SDR sends a custom proposal and a sandbox trial.", "  - September 11, 2025: Ryan accepts the sandbox with a full package plan for after successful trial.", "- Next Steps:", "  - Schedule a meeting — Ryan agreed to a call for a live example.", "  - Follow up email — Alex will send the custom proposal and outline sandbox details.", "  - Schedule a meeting — upon success of the sandbox trial, full package conversation for potential implementation.", "- Overall Sentiments:", "  - Start with skepticism, interest in a case study.", "  - Positive sentiment leans toward keenness on AI for retail, open to seeing live example." ] }';
            HttpRequest req = new HttpRequest();
            req.setEndpoint('https://afllc.onrender.com/email-summary'); // Named Credential recommended
            req.setMethod('POST');
            req.setHeader('Content-Type', 'application/text');
            req.setTimeout(120000);
            req.setBody(bodyInput);

            Http http = new Http();
            HttpResponse res = http.send(req);

            if (res.getStatusCode() == 200) {
                // Parse JSON into wrapper
                EmailSummaryResponse parsedResponse =
                    (EmailSummaryResponse) JSON.deserialize(res.getBody(), EmailSummaryResponse.class);

                String jsonResponse = res.getBody();
                upsertLeadInsight(leadId, jsonResponse);
                return jsonResponse;
            } else {
                throw new CalloutException('Error from service: ' + res.getStatus() + ' - ' + res.getBody());
            }
        } catch (Exception e) {
            throw new AuraHandledException('Callout failed: ' + e.getMessage());
        }
    }

    private static String sfAiSummary(List<EmailMessage> ems, String leadId){

        String emailJson = formatEmailMessages(ems);

        List<Map<String, String>> actions = getSummaryActions();
        String actionsJson = JSON.serialize(actions);

        System.debug('action json->>>' + actionsJson);

        ConnectApi.EinsteinPromptTemplateGenerationsInput genIn =
            new ConnectApi.EinsteinPromptTemplateGenerationsInput();

        Map<String, ConnectApi.WrappedValue> inputParams = new Map<String, ConnectApi.WrappedValue>();
        // email JSON
        ConnectApi.WrappedValue v1 = new ConnectApi.WrappedValue();
        v1.value = emailJson;
        inputParams.put('Input:Email_JSON', v1);

        // actions JSON
        ConnectApi.WrappedValue v2 = new ConnectApi.WrappedValue();
        v2.value = actionsJson;
        inputParams.put('Input:Summary_Actions', v2);

        genIn.inputParams = inputParams;
        genIn.isPreview = false;
        genIn.additionalConfig = new ConnectApi.EinsteinLlmAdditionalConfigInput();
        genIn.additionalConfig.numGenerations = 1;

        try {
            ConnectApi.EinsteinPromptTemplateGenerationsRepresentation out =
                ConnectApi.EinsteinLLM.generateMessagesForPromptTemplate(
                    'Lead_Email_Conversation_Summary',
                    genIn
                );

            String jsonResponse= out.generations[0].text;
            upsertLeadInsight(leadId, jsonResponse);

            return (out.generations != null && !out.generations.isEmpty())
                ? (jsonResponse != null ? jsonResponse : '')
                : '';
        } catch (Exception ex) {
            System.debug('Prompt Template invoke failed: ' + ex.getMessage());
            return '';
        }
    }

    public static void upsertLeadInsight(String leadId, String jsonResponse){
        List<Lead_Agent_Insight__c> existingInsights = [
                SELECT Id, EmailConversationSummary__c
                FROM Lead_Agent_Insight__c
                WHERE Lead__c = :leadId
                LIMIT 1
            ];

        if(!existingInsights.isEmpty()){
            Lead_Agent_Insight__c insight = existingInsights[0];
            insight.EmailConversationSummary__c = jsonResponse;
            update insight;
        }else{
            Lead_Agent_Insight__c newInsight = new Lead_Agent_Insight__c();
            newInsight.EmailConversationSummary__c = jsonResponse;
            newInsight.Lead__c = leadId;
            insert newInsight;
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
        public static String getStoredEmailSummary(String leadId) {
            List<Lead_Agent_Insight__c> insights = [
                SELECT EmailConversationSummary__c
                FROM Lead_Agent_Insight__c
                WHERE Lead__c = :leadId
                LIMIT 1
            ];

            if (!insights.isEmpty() && String.isNotBlank(insights[0].EmailConversationSummary__c)) {
                return insights[0].EmailConversationSummary__c;
            }

            return null;
        }

    @AuraEnabled(cacheable=false)
    public static String getAllSummary(String leadId) {
        if(String.isBlank(leadId)){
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
            ORDER BY CreatedDate ASC
        ];


        if(ems.isEmpty()){
            return null;
        }

        // Fetch custom setting
        Lead_Lifecycle_Integration_Manager__c setting = getLifecycleSettings();

        if (setting == null || String.isBlank(setting.Email_Summary_Insights_Source__c)) {
            throw new AuraHandledException('No settings found for Email Summary Insights Source.');
        }

        String source = setting.Email_Summary_Insights_Source__c;

        // Route based on Source
        if (source == 'Salesforce AI') {
            return sfAiAllSummary(leadId);
        }
        else if (source == 'Appsavio LLM') {
            System.debug('do custom llm->>>');
            return doCustomLLMCallout(ems, leadId);
        }
        // else if (source == 'Appsavio LLM Mock') {
        //     return doLLMCallout(ems);
        // }

        return '';

        }

    public static String sfAiAllSummary(String leadId){
        List<Object> activities = new List<Object>();
        Map<Id, String> leadIdToEmail = new Map<Id, String>();
        for (Lead l : [SELECT Id, Email FROM Lead WHERE Id =: leadId AND Email != null]) {
            leadIdToEmail.put(l.Id, l.Email.toLowerCase());
        }
        List<EmailMessage> emails = [
            SELECT Id, Subject, TextBody, FromAddress, MessageDate, ToAddress, CreatedDate
            FROM EmailMessage
            WHERE (FromAddress IN :leadIdToEmail.values() OR ToAddress IN :leadIdToEmail.values())
            ORDER BY MessageDate ASC
        ];
        for (EmailMessage em : emails) {
            Map<String, Object> recordMap = new Map<String, Object>();
            recordMap.put('type', 'EmailMessage');
            recordMap.put('Id', em.Id);
            recordMap.put('Subject', em.Subject);
            recordMap.put('FromAddress', em.FromAddress);
            recordMap.put('ToAddress', em.ToAddress);
            recordMap.put('CreatedDate', em.CreatedDate);
            recordMap.put('TextBody', em.TextBody);
            activities.add(recordMap);
        }
    
        List<Task> tasks = [
            SELECT Id, Subject, Description, ActivityDate, CreatedDate, WhoId, CallType
            FROM Task
            WHERE WhoId =: leadId
            ORDER BY ActivityDate ASC
        ];

        for (Task t : tasks) {
            Map<String, Object> recordMap = new Map<String, Object>();
            recordMap.put('type', 'Task');
            recordMap.put('Id', t.Id);
            recordMap.put('Subject', t.Subject);
            recordMap.put('ActivityDate', t.ActivityDate);
            recordMap.put('CreatedDate', t.CreatedDate);
            recordMap.put('Description', t.Description);
            recordMap.put('CallType', t.CallType);
            activities.add(recordMap);
        }

        // Sort by CreatedDate
        activities.sort(new ActivityDateComparator());

        String emailJson = JSON.serialize(activities);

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
                    'Lead_Activity_Conversation_Summary',
                    genIn
                );

            String jsonResponse = out.generations[0].text;
            upsertLeadInsight(leadId, jsonResponse);

            return (out.generations != null && !out.generations.isEmpty())
                ? (jsonResponse != null ? jsonResponse : '')
                : '';
            } catch (Exception ex) {
                System.debug('Prompt Template invoke failed: ' + ex.getMessage());
                return '';
            }
    }

    // Comparator
    public class ActivityDateComparator implements System.Comparator<Object> {
        public Integer compare(Object a, Object b) {
            Map<String, Object> m1 = (Map<String, Object>)a;
            Map<String, Object> m2 = (Map<String, Object>)b;
            Datetime d1 = (Datetime)m1.get('CreatedDate');
            Datetime d2 = (Datetime)m2.get('CreatedDate');
            if (d1 == d2) return 0;
            return d1 < d2 ? -1 : 1;
        }
    }

    @AuraEnabled(cacheable=false)
    public static String getFollowUpEmail(String leadId) {
        if(String.isBlank(leadId)){
            throw new AuraHandledException('lead Id is required');
        }

        Lead lead = [SELECT Id, Email FROM Lead Where Id =: leadId LIMIT 1];

        if(String.isBlank(lead.Email)){
            return null;
        }

        List<EmailMessage> ems = [
            SELECT Id, CreatedDate, Subject, MessageDate, FromAddress, ToAddress, Incoming, HtmlBody, TextBody
            FROM EmailMessage
            WHERE (FromAddress =: lead.Email OR ToAddress =: lead.Email)
            ORDER BY CreatedDate ASC
        ];

        if(ems.isEmpty()){
            return null;
        }

        String emailJson = formatEmailMessages(ems);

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
                    'Next_Best_Reply_Template',
                    genIn
                );

            String jsonResponse= out.generations[0].text;

            return (out.generations != null && !out.generations.isEmpty())
                ? (jsonResponse != null ? jsonResponse : '')
                : '';
        } catch (Exception ex) {
            System.debug('Prompt Template invoke failed: ' + ex.getMessage());
            return '';
        }
    }

    @AuraEnabled(cacheable=false)
    public static String generateFollowUpDraft(String leadId){
        if (leadId == null) throw new AuraHandledException('leadId required');

        Lead ld = [
            SELECT Id, Name, Email, Company, Title, Industry
            FROM Lead WHERE Id =: leadId
            LIMIT 1
        ];

        Map<String, Object> ctx = new Map<String, Object>{
            'leadId'  => (String)leadId,
            'name'    => ld.Name,
            'email'   => ld.Email,
            'company' => ld.Company,
            'title'   => ld.Title,
            'industry'=> ld.Industry
        };
        String leadContextJson = JSON.serialize(ctx);

        List<Object> activities = new List<Object>();
        Map<Id, String> leadIdToEmail = new Map<Id, String>();
        for (Lead l : [SELECT Id, Email FROM Lead WHERE Id =: leadId AND Email != null]) {
            leadIdToEmail.put(l.Id, l.Email.toLowerCase());
        }
        List<EmailMessage> emails = [
            SELECT Id, Subject, TextBody, FromAddress, MessageDate, ToAddress, CreatedDate
            FROM EmailMessage
            WHERE (FromAddress IN :leadIdToEmail.values() OR ToAddress IN :leadIdToEmail.values())
            ORDER BY MessageDate ASC
        ];
        for (EmailMessage em : emails) {
            Map<String, Object> recordMap = new Map<String, Object>();
            recordMap.put('type', 'EmailMessage');
            recordMap.put('Id', em.Id);
            recordMap.put('Subject', em.Subject);
            recordMap.put('FromAddress', em.FromAddress);
            recordMap.put('ToAddress', em.ToAddress);
            recordMap.put('CreatedDate', em.CreatedDate);
            recordMap.put('TextBody', em.TextBody);
            activities.add(recordMap);
        }
       
        List<Task> tasks = [
            SELECT Id, Subject, Description, ActivityDate, CreatedDate, WhoId, CallType
            FROM Task
            WHERE WhoId =: leadId
            ORDER BY ActivityDate ASC
        ];

        for (Task t : tasks) {
            Map<String, Object> recordMap = new Map<String, Object>();
            recordMap.put('type', 'Task');
            recordMap.put('Id', t.Id);
            recordMap.put('Subject', t.Subject);
            recordMap.put('ActivityDate', t.ActivityDate);
            recordMap.put('CreatedDate', t.CreatedDate);
            recordMap.put('Description', t.Description);
            recordMap.put('CallType', t.CallType);
            activities.add(recordMap);
        }

        // Sort by CreatedDate
        activities.sort(new ActivityDateComparator());

        String emailJson = JSON.serialize(activities);

        ConnectApi.EinsteinPromptTemplateGenerationsInput genIn =
            new ConnectApi.EinsteinPromptTemplateGenerationsInput();

        Map<String, ConnectApi.WrappedValue> inputParams = new Map<String, ConnectApi.WrappedValue>();

        ConnectApi.WrappedValue sel = new ConnectApi.WrappedValue();
        sel.value = leadContextJson;
        inputParams.put('Input:Lead_JSON', sel);

        ConnectApi.WrappedValue lctx = new ConnectApi.WrappedValue();
        lctx.value = emailJson;
        inputParams.put('Input:Email_JSON', lctx);

        genIn.inputParams = inputParams;
        genIn.isPreview = false;
        genIn.additionalConfig = new ConnectApi.EinsteinLlmAdditionalConfigInput();
        genIn.additionalConfig.numGenerations = 1;

        ConnectApi.EinsteinPromptTemplateGenerationsRepresentation out;
        try {
            out = ConnectApi.EinsteinLLM.generateMessagesForPromptTemplate(
                'Follow_Up_Email_Draft',
                genIn
            );
        } catch (Exception ex) {
            System.debug('Compose prompt failed: ' + ex.getMessage());
            throw new AuraHandledException('Email compose failed.');
        }

        String txt = (out.generations != null && !out.generations.isEmpty())
            ? out.generations[0].text : '';

            System.debug('txt message->>>' + txt);

        return txt != null ? txt : '';

    }

    @AuraEnabled
    public static void runActionFlow(String actionLabel, String leadId) {
        // Lookup FlowName from custom metadata
        Summary_Action__mdt act = [
            SELECT MasterLabel, FlowName__c
            FROM Summary_Action__mdt
            WHERE MasterLabel = :actionLabel
            LIMIT 1
        ];

        if (act == null || String.isBlank(act.FlowName__c)) {
            throw new AuraHandledException('No flow mapped for this action.');
        }

        // Prepare Flow inputs
        Map<String, Object> inputs = new Map<String, Object>{
            'recordId' => leadId
        };

        // Start Flow dynamically
        Flow.Interview interview = Flow.Interview.createInterview(act.FlowName__c, inputs);
        interview.start();
        if (interview == null) {
            throw new AuraHandledException('Flow execution failed.');
        }
    }

}