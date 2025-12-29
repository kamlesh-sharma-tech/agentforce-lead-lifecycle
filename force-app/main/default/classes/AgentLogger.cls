public class AgentLogger {

    public static void logAgentActivity(String agentUsed, String userId, String recordId, String prompt, String response, Long responseTime, String apiEndpoint, String feature, Decimal cost, Decimal costNumber) {
        Agent_Activity_Log__c log = new Agent_Activity_Log__c();
        log.Agent_Used__c = agentUsed;
        log.Timestamp__c = System.now();
        log.User_ID__c = userId;
        log.Lead_Opportunity_ID__c = recordId;
        log.Prompt__c = prompt;
        log.Response__c = response;
        log.Response_Time_ms__c = responseTime;
        log.Agent_API_Endpoint__c = apiEndpoint;
        log.Feature__c = feature;
        log.Cost__c = cost;
        log.Cost_Number__c = costNumber;

        insert log;
    }
    
    public static Decimal getCostForAgent(String agentName) {
        Agent_Cost_Config__mdt config = [
            SELECT Cost_Per_Call__c
            FROM Agent_Cost_Config__mdt
            WHERE Agent_Name__c =: agentName
            LIMIT 1
        ];

        return config != null ? config.Cost_Per_Call__c : 0;
    }
}