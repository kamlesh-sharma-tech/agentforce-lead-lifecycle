public with sharing class LeadRoutingController {
    @AuraEnabled(cacheable=false)
    public static List<ServiceResourceWrapper> getActiveServiceResources(Integer limitCount) {
        try {
            List<ServiceResourceWrapper> serviceResources = new List<ServiceResourceWrapper>();
            
            List<ServiceResource> resources = [
                SELECT Id, Name, RelatedRecord.Name, RelatedRecordId, IsActive, ResourceType
                FROM ServiceResource 
                WHERE IsActive = true 
                AND RelatedRecordId != null
                LIMIT :limitCount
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
                    ServiceResourceWrapper wrapper = new ServiceResourceWrapper();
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

    public class ServiceResourceWrapper {
        @AuraEnabled public String serviceResourceId;
        @AuraEnabled public String userId;
        @AuraEnabled public String name;
        @AuraEnabled public String title;
        @AuraEnabled public Boolean isActive;
    }
}