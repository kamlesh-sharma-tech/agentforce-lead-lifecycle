public with sharing class GetIndustryPicklistValues {
    public class RequestWrapper {
        @InvocableVariable(required=true label='Lead Id')
        public Id recordId;
    }

    public class ResultWrapper {
        @InvocableVariable(label='Industry JSON')
        public String industryJson;
    }

    @InvocableMethod(label='Get Lead Industry Picklist JSON' 
                     description='Returns picklist values of Lead.Required_Industry__c and current value as JSON')
    public static List<ResultWrapper> getLeadIndustryJson(List<RequestWrapper> requests) {
        List<ResultWrapper> results = new List<ResultWrapper>();
        
        for (RequestWrapper req : requests) {
            ResultWrapper wrapper = new ResultWrapper();
            
            // 1. Get picklist values from schema
            Schema.DescribeFieldResult fieldResult = Lead.Required_Industry__c.getDescribe();
            List<Schema.PicklistEntry> picklistEntries = fieldResult.getPicklistValues();
            
            List<String> values = new List<String>();
            for (Schema.PicklistEntry entry : picklistEntries) {
                if (entry.isActive()) {
                    values.add(entry.getValue());
                }
            }
        
            // 2. Directly serialize the list (no key)
            wrapper.industryJson = JSON.serialize(values);
            results.add(wrapper);
        }
        
        return results;
    }
}