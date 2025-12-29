public class LeadScoringAction {
    
    @InvocableMethod(label='Fetch Lead Scoring Rules' description='Fetch nested Lead Scoring Rules with up to two levels of children.')
    public static List<LeadScoringRuleWrapper> fetchLeadScoringRules(List<String> ruleIds) {
        Set<String> parentIds = new Set<String>(ruleIds);
        Map<Id, List<Lead_Scoring_Rule__c>> parentToChildMap = new Map<Id, List<Lead_Scoring_Rule__c>>();
        Map<Id, Lead_Scoring_Rule__c> allRulesMap = new Map<Id, Lead_Scoring_Rule__c>();
        
        // Query all possible parent, child, and grandchild rules
        List<Lead_Scoring_Rule__c> allRules = [
            SELECT Id, Name, Score_Weight__c, Lookup_Rule__c, Lookup_Rule__r.Lookup_Rule__c
            FROM Lead_Scoring_Rule__c
            //WHERE Id IN :parentIds OR Lookup_Rule__c IN :parentIds OR Lookup_Rule__r.Lookup_Rule__c IN :parentIds
        ];
        
        // Populate the main map and the parent-child map
        for (Lead_Scoring_Rule__c rule : allRules) {
            allRulesMap.put(rule.Id, rule);
            if (rule.Lookup_Rule__c != null) {
                if (!parentToChildMap.containsKey(rule.Lookup_Rule__c)) {
                    parentToChildMap.put(rule.Lookup_Rule__c, new List<Lead_Scoring_Rule__c>());
                }
                parentToChildMap.get(rule.Lookup_Rule__c).add(rule);
            }
            else{
                parentIds.add( rule.Id );
            }
        }
        
        // Build the final JSON hierarchy
        List<LeadScoringRuleWrapper> result = new List<LeadScoringRuleWrapper>();
        for (String parentId : parentIds) {
            if (allRulesMap.containsKey(parentId)) {
                Lead_Scoring_Rule__c rootRule = allRulesMap.get(parentId);
                result.add(buildRuleHierarchy(rootRule, parentToChildMap, 2));
            }
        }
        return result;
    }
    
    private static LeadScoringRuleWrapper buildRuleHierarchy(Lead_Scoring_Rule__c rule, Map<Id, List<Lead_Scoring_Rule__c>> parentToChildMap, Integer level) {
        
        LeadScoringRuleWrapper wrapper = new LeadScoringRuleWrapper(rule.Name, (Double)rule.Score_Weight__c);

        if (level > 0 && parentToChildMap.containsKey(rule.Id)) {
            for (Lead_Scoring_Rule__c childRule : parentToChildMap.get(rule.Id)) {
                LeadScoringRuleWrapper childWrapper = buildRuleHierarchy(childRule, parentToChildMap, level - 1);
                if( wrapper.childRules == null ){
                    wrapper.childRules = new List<LeadScoringRuleWrapper>();
                }
                wrapper.childRules.add(childWrapper);
            }
        }
        return wrapper;
    }
    
    public class LeadScoringRuleWrapper {
        @InvocableVariable
        public String name;
        
        @InvocableVariable
        public Double score;
        
        @InvocableVariable
        public List<LeadScoringRuleWrapper> childRules;
        
        public LeadScoringRuleWrapper(String name, Double score) {
            this.name = name;
            this.score = score;
        }
    }
}