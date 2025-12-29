public with sharing class ConversationController {

    @AuraEnabled(cacheable=false)
    public static String getAllSummaryFromAgent(String leadId) {
        // Step 1: Invoke Copilot
        Invocable.Action action = Invocable.Action.createCustomAction(
            'generateAiAgentResponse',
            'Copilot_for_Salesforce' 
        );

        String userPrompt = 'Summarize emails, tasks, and calls for Lead ' + leadId;
        action.setInvocationParameter('userMessage', userPrompt);

        List<Invocable.Action.Result> results = action.invoke();
        Invocable.Action.Result result = results[0];

        if (!result.isSuccess()) {
            throw new AuraHandledException('Agent call failed: ' + result.getErrors());
        }

        String jsonResponse = String.valueOf(result.getOutputParameters().get('agentResponse'));

        Map<String, Object> parsed = (Map<String, Object>) JSON.deserializeUntyped(jsonResponse);
        String summaryText = (String) parsed.get('value');

        Lead leadToUpdate = [SELECT Id, AI_Conversation_Summary__c FROM Lead WHERE Id = :leadId LIMIT 1];
        leadToUpdate.AI_Conversation_Summary__c = summaryText;
        update leadToUpdate;

        return summaryText;
    }

    @AuraEnabled(cacheable=true)
    public static String getFollowUpEmail(String leadId) {
        Invocable.Action action = Invocable.Action.createCustomAction(
            'generateAiAgentResponse',
            'Copilot_for_Salesforce'
        );

        String userPrompt = 'Generate a personalized follow-up email for lead: ' + leadId;

        action.setInvocationParameter('userMessage', userPrompt);

        List<Invocable.Action.Result> results = action.invoke();
        Invocable.Action.Result result = results[0];

        if (!result.isSuccess()) {
            throw new AuraHandledException('Agent call failed: ' + result.getErrors());
        }

        String jsonResponse = String.valueOf(result.getOutputParameters().get('agentResponse'));

        // Map<String, Object> parsed = (Map<String, Object>) JSON.deserializeUntyped(jsonResponse);
        // String followUpEmail = (String) parsed.get('value');

        return jsonResponse;
    }

}