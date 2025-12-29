public with sharing class LeadActivityTimeline {

    public class Request {
        @InvocableVariable(required=true)
        public Id leadId;
    }

    public class Response {
        @InvocableVariable
        public String activityDates;
    }

    @InvocableMethod(label='Get Activity Dates' description='Returns a list of Datetime values from EmailMessage and Engagement Interaction.')
    public static List<Response> getActivityDates(List<Request> requests) {
        List<Response> results = new List<Response>();
        if (requests.isEmpty()){
            return results;
        }
        Set<Id> leadIds = new Set<Id>();
        for (Request req : requests) {
            if (req.leadId != null) {
                leadIds.add(req.leadId);
            }
        }

        Map<Id, String> leadIdToEmail = new Map<Id, String>();
        for (Lead l : [SELECT Id, Email FROM Lead WHERE Id IN :leadIds AND Email != null]) {
            leadIdToEmail.put(l.Id, l.Email.toLowerCase());
        }
        List<EmailMessage> emails = [
            SELECT Id, Subject, TextBody, FromAddress, incoming, MessageDate, ToAddress, CreatedDate, FirstOpenedDate, LastOpenedDate
            FROM EmailMessage
            WHERE FromAddress IN :leadIdToEmail.values()
               OR ToAddress IN :leadIdToEmail.values()
            ORDER BY MessageDate ASC
        ];

        List<Datetime> activityDates = new List<Datetime>();
        for (EmailMessage em : emails) {
            if(em.incoming){
                activityDates.add(em.CreatedDate);
            }
            else if (em.FirstOpenedDate != null){
                activityDates.add(em.FirstOpenedDate);
            }
            else if(em.LastOpenedDate != null){
                activityDates.add(em.LastOpenedDate);
            }
        }

        List<Engagement_Interaction__c> interactions = [
            SELECT Id, CreatedDate
            FROM Engagement_Interaction__c
            WHERE Lead__c IN: leadIds
        ];
        for (Engagement_Interaction__c ei : interactions) {
            activityDates.add(ei.CreatedDate);
        }

        Response res = new Response();
        res.activityDates = JSON.serialize(activityDates);
        results.add(res);

        return results;
    }
}