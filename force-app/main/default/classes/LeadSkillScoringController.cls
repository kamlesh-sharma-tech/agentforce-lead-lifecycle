public with sharing class LeadSkillScoringController {

    @AuraEnabled(cacheable=false)
    public static String getLeadSkillScores(String leadId) {
        if(leadId == null){
            throw new AuraHandledException('leadId is required');
        }

        Lead ld = [
            SELECT Id, Required_Industry__c, Title, Country, Company, NumberOfEmployees
            FROM Lead
            WHERE Id = :leadId
            LIMIT 1
        ];

        Map<String, Object> ctx = new Map<String, Object>{
            'leadId'  => (String)leadId,
            'industry'    => ld.Required_Industry__c,
            'title'   => ld.Title,
            'country' => ld.Country,
            'company'   => ld.Company,
            'employee_size'=> ld.NumberOfEmployees
        };
        String leadContextJson = JSON.serialize(ctx);

        List<Industry_Preference__mdt> mdts = [
            SELECT MasterLabel,
                Preference_Points__c
            FROM Industry_Preference__mdt
        ];

        List<Map<String,Object>> prefs = new List<Map<String,Object>>();
        for (Industry_Preference__mdt rec : mdts) {
            prefs.add(new Map<String,Object>{
                'label'       => rec.MasterLabel,
                'points'    => rec.Preference_Points__c
            });
        }
        String industryPrefsJson = JSON.serialize(prefs);
        System.debug('Industry Preference Json->>>' + industryPrefsJson);

        ConnectApi.EinsteinPromptTemplateGenerationsInput genIn =
            new ConnectApi.EinsteinPromptTemplateGenerationsInput();

        Map<String, ConnectApi.WrappedValue> inputParams = new Map<String, ConnectApi.WrappedValue>();
        ConnectApi.WrappedValue lctx = new ConnectApi.WrappedValue();
        lctx.value = leadContextJson;
        inputParams.put('Input:Lead_JSON', lctx);

        ConnectApi.WrappedValue ipref = new ConnectApi.WrappedValue();
        ipref.value = industryPrefsJson;
        inputParams.put('Input:Industry_Preference', ipref);

        genIn.inputParams = inputParams;
        genIn.isPreview = false;
        genIn.additionalConfig = new ConnectApi.EinsteinLlmAdditionalConfigInput();
        genIn.additionalConfig.numGenerations = 1;

		try {
            ConnectApi.EinsteinPromptTemplateGenerationsRepresentation out =
                ConnectApi.EinsteinLLM.generateMessagesForPromptTemplate(
                    'Lead_Skill_Scoring_Template',
                    genIn
                );

                System.debug('prompt response->>>>' + out.generations[0].text);

            List<Lead_Agent_Insight__c> existingInsights = [
                SELECT Id, LeadSkillScoring__c
                FROM Lead_Agent_Insight__c
                WHERE Lead__c = :leadId
                LIMIT 1
            ];

            if(!existingInsights.isEmpty()){
                Lead_Agent_Insight__c insight = existingInsights[0];
                insight.LeadSkillScoring__c = out.generations[0].text;
                update insight;
            }else{
                Lead_Agent_Insight__c newInsight = new Lead_Agent_Insight__c();
                newInsight.LeadSkillScoring__c = out.generations[0].text;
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
    public static Boolean hasIndustryChanged(String leadId) {
        // Query the Lead history or old vs new value check
        Lead leadRecord = [
            SELECT Required_Industry__c, LastModifiedDate
            FROM Lead
            WHERE Id = :leadId
            LIMIT 1
        ];

        // Query the latest history entry for Required_Industry__c
        List<LeadHistory> histories = [
            SELECT Field, OldValue, NewValue
            FROM LeadHistory
            WHERE LeadId = :leadId AND Field = 'Required_Industry__c'
            ORDER BY CreatedDate DESC
            LIMIT 1
        ];

        if (!histories.isEmpty()) {
            LeadHistory recent = histories[0];
            if (recent.OldValue != recent.NewValue) {
                return true; // field updated
            }
        }
        return false;
    }

    @AuraEnabled(cacheable=true)
    public static String fetchLeadSkillScores(String leadId) {
        try {
            if (String.isBlank(leadId)) {
                throw new AuraHandledException('leadId is required');
            }

            List<Lead_Agent_Insight__c> insight = [
                SELECT LeadSkillScoring__c
                FROM Lead_Agent_Insight__c
                WHERE Lead__c = :leadId
                LIMIT 1
            ];

            if (!insight.isEmpty() && String.isNotBlank(insight[0].LeadSkillScoring__c)) {
                return insight[0].LeadSkillScoring__c;
            }
            return '';

        } catch (Exception ex) {
            System.debug('Error in fetchLeadSkillScores: ' + ex.getMessage());

            throw new AuraHandledException('Unable to fetch lead skill scores. Please try again later.');
        }
    }

    //New method to get all active service resources
    @AuraEnabled(cacheable=false)
    public static List<ResourceWrapper> getAllActiveServiceResources() {
        try {
            List<ResourceWrapper> serviceResources = new List<ResourceWrapper>();

            List<ServiceResource> resources = [
                SELECT Id, Name, RelatedRecord.Name, RelatedRecordId, IsActive, ResourceType
                FROM ServiceResource
                WHERE IsActive = true
                AND RelatedRecordId != null
            ];

            Set<Id> userIds = new Set<Id>();
            for(ServiceResource sr : resources) {
                userIds.add(sr.RelatedRecordId);
            }

            Map<Id, User> userMap = new Map<Id, User>([
                SELECT Id, Name, Title, IsActive
                FROM User
                WHERE Id IN :userIds
                AND IsActive = true
            ]);

            for(ServiceResource sr : resources) {
                User u = userMap.get(sr.RelatedRecordId);
                if(u != null) {
                    ResourceWrapper wrapper = new ResourceWrapper();
                    wrapper.serviceResourceId = sr.Id;
                    wrapper.userId = u.Id;
                    wrapper.name = u.Name;
                    wrapper.title = u.Title;
                    wrapper.isActive = u.IsActive;
                    serviceResources.add(wrapper);
                }
            }

            return serviceResources;

        } catch(Exception e) {
            throw new AuraHandledException('Error fetching service resources: ' + e.getMessage());
        }
    }

    @AuraEnabled
    public static String routeLeadToAgent(Id leadId, Id serviceResourceId) {
        if (leadId == null || serviceResourceId == null) {
            throw new AuraHandledException('leadId and serviceResourceId are required.');
        }

        try {
            Map<String, Object> inputs = new Map<String, Object>{
                'recordId' => (String) leadId,
                'serviceResourceId' => (String) serviceResourceId
            };

            Flow.Interview.Lead_Score_Based_Routing flowInterview =
                new Flow.Interview.Lead_Score_Based_Routing(inputs);
            flowInterview.start();

            Object aw = flowInterview.getVariableValue('agentWorkId'); // change name if different
            return aw == null ? null : String.valueOf(aw);

        } catch (Exception e) {
            // Surface a clean message to LWC
            throw new AuraHandledException('Routing failed: ' + e.getMessage());
        }
    }

    @AuraEnabled
    public static void routeThroughOmni(Id leadId, String skills) {
        if (leadId == null || skills == null) {
            throw new AuraHandledException('leadId and skills are required.');
        }

        try {
            Map<String, Object> inputs = new Map<String, Object>{
                'recordId' => (String) leadId,
                'skillsList' => (String) skills
            };

            Flow.Interview.Lead_Skill_Based_Routing flowInterview =
                new Flow.Interview.Lead_Skill_Based_Routing(inputs);
            flowInterview.start();

        } catch (Exception e) {
            // Surface a clean message to LWC
            throw new AuraHandledException('Routing failed: ' + e.getMessage());
        }
    }

    // New method to get Service Resources based on skill scores
    @AuraEnabled(cacheable=false)
    public static List<MatchingUserWrapper> getMatchingServiceResources(String skillScoreJSON) {
        List<MatchingUserWrapper> results = new List<MatchingUserWrapper>();

        try {
            SkillScoreWrapper scores = (SkillScoreWrapper) JSON.deserialize(skillScoreJSON, SkillScoreWrapper.class);
            if (scores == null){
                return results;
            }

            String industrySkillName = scores.industryName;
            Map<String, Integer> requiredScores = new Map<String, Integer>{
                industrySkillName => scores.industryScore,
                'Role'            => scores.roleScore,
                'Region'          => scores.regionScore
            };

            // Fetch Skill Ids
            Map<String, Id> skillNameToId = new Map<String, Id>();
            for (Skill skill : [
                SELECT Id, MasterLabel
                FROM Skill
                WHERE MasterLabel IN :requiredScores.keySet()
            ]) {
                skillNameToId.put(skill.MasterLabel, skill.Id);
            }
            if (skillNameToId.isEmpty()) return results;
            System.debug('skillNameToId===='+ skillNameToId);
            String allSkills = String.join(skillNameToId.values(), ',');
            Set<Id> serviceResourceIds = new Set<Id>();
            Set<Id> userIds = new Set<Id>();

            for (ServiceResourceSkill srs : [
                SELECT ServiceResourceId, ServiceResource.RelatedRecordId
                FROM ServiceResourceSkill
                WHERE SkillId IN :skillNameToId.values()
                AND (EffectiveEndDate = null OR EffectiveEndDate >= TODAY)
                AND EffectiveStartDate <= TODAY
            ]) {
                serviceResourceIds.add(srs.ServiceResourceId);
                userIds.add(srs.ServiceResource.RelatedRecordId);
            }
            System.debug('userIds==='+ userIds);
            System.debug('serviceResourceIds==='+ serviceResourceIds);
            Map<Id, Boolean> userIdToPresence = new Map<Id, Boolean>();
            for (UserServicePresence presence : [
                SELECT Id, ServicePresenceStatus.DeveloperName, OwnerId, IsCurrentState
                FROM UserServicePresence
                WHERE OwnerId IN: userIds AND IsCurrentState = true
            ]) {
                userIdToPresence.put(presence.OwnerId, true);
            }
            // Query resources
            List<ServiceResource> resources = [
                SELECT Id, Name, RelatedRecordId, RelatedRecord.Title, RelatedRecord.isActive, RelatedRecord.Name, RelatedRecord.Email, IsActive,
                    (SELECT Id, SkillId, Skill.MasterLabel, SkillLevel
                        FROM ServiceResourceSkills
                        WHERE SkillId IN :skillNameToId.values()
                        AND (EffectiveEndDate = null OR EffectiveEndDate >= TODAY)
                        AND EffectiveStartDate <= TODAY)
                FROM ServiceResource
                WHERE IsActive = true
                //AND RelatedRecordId IN :activeUserIds
                AND Id IN :serviceResourceIds
            ];
            System.debug('results==='+ results);

            for (ServiceResource sr : resources) {
                Boolean omniActive = userIdToPresence.get(sr.RelatedRecordId);
                system.debug('omniActive=='+ omniActive);
                Map<String, Integer> matchedLevels = new Map<String, Integer>();
                Map<String, Integer> scoreDifferences = new Map<String, Integer>();
                Boolean meetsAll = true;
                for (String skillName : requiredScores.keySet()) {
                    Id skillId = skillNameToId.get(skillName);
                    Integer requiredLevel = requiredScores.get(skillName);

                    Boolean hasSkill = false;
                    for (ServiceResourceSkill srs : sr.ServiceResourceSkills) {
                        if (srs.SkillId == skillId && srs.SkillLevel != null && srs.SkillLevel >= requiredLevel) {
                            matchedLevels.put(skillName, (Integer)srs.SkillLevel);
                            hasSkill = true;
                            break;
                        }
                    }
                    if (!hasSkill) {
                        meetsAll = false;
                        break;
                    }
                }
                if (meetsAll && sr.RelatedRecordId != null) {
                    MatchingUserWrapper wrap = new MatchingUserWrapper(sr, omniActive);
                    wrap.matchedLevels = matchedLevels;
                    system.debug('wrap.skills before ==='+ wrap.skills);
                    wrap.skills = allSkills;
                    system.debug('wrap.skills==='+ wrap.skills);
                    results.add(wrap);
                }
            }
            results.sort();

        } catch (Exception ex) {
            System.debug('Error: ' + ex.getMessage());
        }

        return results;
    }

    public class MatchingUserWrapper implements Comparable {
        @AuraEnabled public ServiceResourceWrapper serviceResource { get; set; }
        @AuraEnabled public Map<String, Integer> matchedLevels { get; set; } // skill → level
        @AuraEnabled public String skills { get; set; }

        public MatchingUserWrapper(ServiceResource sr, Boolean omniActive) {
            if (sr != null) {
                this.serviceResource = new ServiceResourceWrapper(sr, omniActive);
            } else {
                this.serviceResource = null;
            }
            this.matchedLevels = new Map<String, Integer>();
        }

        public Integer compareTo(Object o) {
            MatchingUserWrapper other = (MatchingUserWrapper) o;

            // 1 Compare levels for common skills
            Set<String> commonSkills = new Set<String>(this.matchedLevels.keySet());
            commonSkills.retainAll(other.matchedLevels.keySet());

            for (String skillName : commonSkills) {
                Integer thisLevel = this.matchedLevels.get(skillName);
                Integer otherLevel = other.matchedLevels.get(skillName);

                if (thisLevel != otherLevel) {
                    return (thisLevel > otherLevel) ? -1 : 1; // higher level first
                }
            }

            // 2 Fallback by alphabetical name
            String thisName = this.serviceResource != null ? this.serviceResource.name != null ? this.serviceResource.name.toLowerCase() : '' : '';
            String otherName = other.serviceResource != null ? other.serviceResource.name != null ? other.serviceResource.name.toLowerCase() : '' : '';
            return thisName.compareTo(otherName);
        }
    }

    // ⚡ Wrapper for ServiceResource only
    public class ServiceResourceWrapper {
        @AuraEnabled public String serviceResourceId { get; set; }
        @AuraEnabled public String userId { get; set; }
        @AuraEnabled public String name { get; set; }
        @AuraEnabled public String title { get; set; }
        @AuraEnabled public Boolean isActive { get; set; }
        @AuraEnabled public Boolean isOmniActive { get; set; }

        public ServiceResourceWrapper(ServiceResource sr, Boolean omniActive) {
            this.serviceResourceId = sr.Id;
            this.userId = sr.RelatedRecordId;
            this.name = sr.RelatedRecord != null ? sr.RelatedRecord.Name : sr.Name;
            this.title = sr.RelatedRecord != null ? sr.RelatedRecord.Title : null;
            this.isActive = sr.IsActive;
            this.isOmniActive = omniActive;
        }
    }

    // ⚡ Wrapper for skill scores JSON
    public class SkillScoreWrapper {
        @AuraEnabled public Integer industryScore { get; set; }
        @AuraEnabled public Integer roleScore { get; set; }
        @AuraEnabled public Integer regionScore { get; set; }
        @AuraEnabled public String industryName { get; set; }
    }

    public class ResourceWrapper {
        @AuraEnabled public String serviceResourceId;
        @AuraEnabled public String userId;
        @AuraEnabled public String name;
        @AuraEnabled public String title;
        @AuraEnabled public Boolean isActive;
    }
}