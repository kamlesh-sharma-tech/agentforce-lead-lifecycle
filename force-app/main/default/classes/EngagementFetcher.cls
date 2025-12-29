public with sharing class EngagementFetcher {
    @AuraEnabled(cacheable=false)
    public static String getLeadEngagementInsights(String leadId) {

        System.debug('inside lead engagement method->>');

        List<Engagement_Interaction__c> interactions = [
            SELECT Id, Engagement_Type__c, Clicked_Link__c, Webinar_Name__c, Blog_visited_name__c, CreatedDate
            FROM Engagement_Interaction__c
            WHERE Lead__c = :leadId
            ORDER BY CreatedDate DESC
            LIMIT 200
        ];

        List<Map<String, Object>> items = new List<Map<String, Object>>();
        for (Engagement_Interaction__c e : interactions) {
            Map<String, Object> row = new Map<String, Object>{
                'actionType' => (String)e.Engagement_Type__c
            };
            if ('Link Clicked'.equalsIgnoreCase(e.Engagement_Type__c)) {
                row.put('clickedLink', e.Clicked_Link__c);
            } else if ('Webinar Attended'.equalsIgnoreCase(e.Engagement_Type__c)) {
                row.put('webinarName', e.Webinar_Name__c);
            } else if ('Blog Visited'.equalsIgnoreCase(e.Engagement_Type__c)) {
                row.put('blogTitle', e.Blog_visited_name__c);
            }
            items.add(row);
        }
        String engagementJson = JSON.serialize(items);

        System.debug('engagementJson->>' + engagementJson);

        ConnectApi.EinsteinPromptTemplateGenerationsInput genIn =
            new ConnectApi.EinsteinPromptTemplateGenerationsInput();

        Map<String, ConnectApi.WrappedValue> inputParams = new Map<String, ConnectApi.WrappedValue>();
        ConnectApi.WrappedValue v = new ConnectApi.WrappedValue();
        v.value = engagementJson; 
        inputParams.put('Input:Engagement_JSON', v);

        genIn.inputParams = inputParams;
        genIn.isPreview = false;
        genIn.additionalConfig = new ConnectApi.EinsteinLlmAdditionalConfigInput();
        genIn.additionalConfig.numGenerations = 1;

        try {
            ConnectApi.EinsteinPromptTemplateGenerationsRepresentation out =
                ConnectApi.EinsteinLLM.generateMessagesForPromptTemplate(
                    'Search_Engagement_Related_Articles',
                    genIn
                );

            System.debug('out.generations output->>>' + out.generations[0].text);

            return (out.generations != null && !out.generations.isEmpty())
                ? (out.generations[0].text != null ? out.generations[0].text : '')
                : '';
        } catch (Exception ex) {
            System.debug('Prompt Template invoke failed: ' + ex.getMessage());
            return '';
        }
    }
}