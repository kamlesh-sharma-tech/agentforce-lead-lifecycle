public with sharing class GetDataQualityFeedbacks {

    public class OutputWrapper {
        @InvocableVariable(label='Serialized JSON Output')
        public String serializedJson;
    }

    @InvocableMethod(label='Get Agent Feedback JSON')
    public static List<OutputWrapper> getAgentFeedbackJson(List<String> input) {
        // Query Data_Quality_Field__c and related Agent_Feedback__c
        List<Data_Quality_Field__c> fieldsWithFeedback = [
            SELECT Name, 
                   (SELECT Data_Quality__r.Name, Feedback_Description__c FROM Agent_Feedbacks__r Where Active__c = True)
            FROM Data_Quality_Field__c
        ];
    
        // Construct the final map
        Map<String, List<String>> resultMap = new Map<String, List<String>>();
    
        for (Data_Quality_Field__c dqf : fieldsWithFeedback) {
            List<String> feedbackList = new List<String>();
            for (Agent_Feedback__c feedback : dqf.Agent_Feedbacks__r) {
                feedbackList.add(feedback.Feedback_Description__c);
            }
            resultMap.put(dqf.Name, feedbackList);
        }
    
        // Serialize the map to JSON
        String serializedJson = JSON.serialize(resultMap);
    
        // Return as list of OutputWrapper
        OutputWrapper output = new OutputWrapper();
        output.serializedJson = serializedJson;
    
        return new List<OutputWrapper>{ output };
    }
}