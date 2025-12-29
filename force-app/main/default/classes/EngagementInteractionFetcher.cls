public with sharing class EngagementInteractionFetcher {
    @AuraEnabled(cacheable=false)
    public static String getLeadEngagementInsights(String leadId) {

        System.debug('inside lead engagement method->>');

        List<Engagement_Interaction__c> interactions = [
            SELECT Id, Engagement_Type__c, Clicked_Link__c, Webinar_Name__c, Blog_visited_name__c, CreatedDate
            FROM Engagement_Interaction__c
            WHERE Lead__c = :leadId
            ORDER BY CreatedDate DESC
        ];

        if(interactions.isEmpty()){
            return null;
        }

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
                    'Search_Engagement_Related_Articles1',
                    genIn
                );

            System.debug('out.generations output->>>' + out.generations[0].text);

            List<Lead_Agent_Insight__c> existingInsights = [
                SELECT Id, ContentRecommendationInsghts__c
                FROM Lead_Agent_Insight__c
                WHERE Lead__c = :leadId
                LIMIT 1
            ];

            System.debug('existing insight->>>' + existingInsights);

            if(!existingInsights.isEmpty()){
                Lead_Agent_Insight__c insight = existingInsights[0];
                insight.ContentRecommendationInsghts__c = out.generations[0].text;
                update insight;
            }else{
                Lead_Agent_Insight__c newInsight = new Lead_Agent_Insight__c();
                newInsight.ContentRecommendationInsghts__c = out.generations[0].text;
                newInsight.Lead__c = leadId;
                insert newInsight;
            }

            return (out.generations != null && !out.generations.isEmpty())
                ? (out.generations[0].text != null ? out.generations[0].text : '')
                : '';
        } catch (Exception ex) {
            System.debug('Prompt Template invoke failed: ' + ex.getMessage());
            return '';
        }
    }
    
    @AuraEnabled(cacheable=true)
    public static String getStoredContentRecommendedInsight(String leadId) {
        List<Lead_Agent_Insight__c> insights = [
            SELECT ContentRecommendationInsghts__c
            FROM Lead_Agent_Insight__c
            WHERE Lead__c = :leadId
            LIMIT 1
        ];


        if (!insights.isEmpty() && String.isNotBlank(insights[0].ContentRecommendationInsghts__c)) {
            return insights[0].ContentRecommendationInsghts__c;
        }

        return null;
    }
    
}