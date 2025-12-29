public without sharing class DuplicateInsightsController {

    @AuraEnabled(cacheable=false)
    public static String getDuplicateInsights(String recordId) {
        try {

            Long startTime = DateTime.now().getTime();
            // Step 1: Set input variables for the flow
            Map<String, Object> inputVariables = new Map<String, Object>();
            inputVariables.put('recordId', recordId); // example input

            // Start the flow
            Flow.Interview.Get_Duplicate_Leads_Insights flowInstance =
                new Flow.Interview.Get_Duplicate_Leads_Insights(inputVariables);

            // Run the flow
            flowInstance.start();

            String response = (String)flowInstance.getVariableValue('AgentResponse');

            String userPrompt = 'Find Duplicate Leads for ' + recordId + ' and return in defined JSON format';
            Long endTime = DateTime.now().getTime();
            Long responseTime = endTime - startTime;

            String agentName = 'Agentforce';
            Decimal cost = AgentLogger.getCostForAgent(agentName);
            Decimal costNumber = AgentLogger.getCostForAgent(agentName);

            // Log the activity
            AgentLogger.logAgentActivity(
                'Agentforce',                             // Agent Used
                UserInfo.getUserId(),                   // User ID
                recordId,                                  // Record ID
                userPrompt,                             // Prompt
                response,                           // Response
                responseTime,                           // Time taken
                'Copilot_for_Salesforce',                // API Endpoint (or endpoint label)
                'Duplicate Lead Insights',
                cost,
                costNumber
            );

            return response;

        } catch (Exception ex) {
            throw new AuraHandledException('Error getting duplicate insights: ' + ex.getMessage());
        }
    }

    /*This function handles the merging of the duplicate leads*/
    @AuraEnabled(cacheable=false)
    public static void mergeDuplicateLeads(String recordId, List<String> duplicateLeadIds) {

        //Create master Lead
        List<Lead> duplicateLeads = new List<Lead>();
        Lead masterLead = new Lead(Id=recordId);

        // Create duplicate Leads
        for(integer i = 0; i < duplicateLeadIds.size(); i++){
            Lead duplead = new Lead(Id = duplicateLeadIds[i]);
            duplicateLeads.add(duplead);
        }

        //merge the duplicate leads using merge funciton
        Database.MergeResult[] results = Database.merge(masterLead, duplicateLeads, false);
        for(Database.MergeResult res : results) {
            if (res.isSuccess()) {
                // Get the master ID from the result and validate it
                System.debug('Master record ID: ' + res.getId());
                System.assertEquals(masterLead.Id, res.getId());

                // Get the IDs of the merged records and display them
                List<Id> mergedIds = res.getMergedRecordIds();
                System.debug('IDs of merged records: ' + mergedIds);
            }
            else {
                for(Database.Error err : res.getErrors()) {
                    // Write each error to the debug output
                    System.debug(err.getMessage());
                    throw new AuraHandledException('Error merging duplicate leads: ' + err.getMessage());
                }
            }
        }
    }
}