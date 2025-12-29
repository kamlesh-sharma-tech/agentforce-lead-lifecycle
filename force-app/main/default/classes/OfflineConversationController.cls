public with sharing class OfflineConversationController {

    @AuraEnabled
    public static void saveConversation(String leadId, String type, Datetime dateAndTime, String notes, String participants) {

        System.debug('Lead Id->>' + leadId);

        Offline_Conversation__c convo = new Offline_Conversation__c(
            Lead__c = leadId,
            Conversation_Type__c = type,
            Date_Time__c = dateAndTime,
            Notes__c = notes,
            Participants__c = participants,
            Manually_Added__c = true
        );
        insert convo;
    }

    @AuraEnabled(cacheable=true)
    public static List<Object> getConversations(Id leadId) {
        List<Object> allConvos = new List<Object>();

        List<Offline_Conversation__c> manualConvos = [
            SELECT Id, Conversation_Type__c, Date_Time__c, Participants__c, Notes__c, CreatedBy.Name
            FROM Offline_Conversation__c
            WHERE Lead__c = :leadId
            ORDER BY Date_Time__c DESC
        ];

        List<Task> tasks = [
            SELECT Id, Subject, ActivityDate, Description, CreatedBy.Name
            FROM Task
            WHERE WhoId = :leadId
            AND Status != 'Completed'
            ORDER BY ActivityDate DESC
        ];

        allConvos.addAll(manualConvos);
        allConvos.addAll(tasks);

        return allConvos;
    }


}