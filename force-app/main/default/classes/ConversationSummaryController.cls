public with sharing class ConversationSummaryController {
    
    @AuraEnabled
    public static String fetchLeadConversationData(Id leadId) {
        try {
            Lead leadRecord = [SELECT Id, Name, Company FROM Lead WHERE Id = :leadId];
            
            Map<String, Object> conversationData = new Map<String, Object>();
            
            // Fetch Email Messages
            List<EmailMessage> emails = [
                SELECT Id, Subject, TextBody, HtmlBody, FromAddress, ToAddress, 
                       MessageDate, Incoming, Status
                FROM EmailMessage 
                WHERE RelatedToId = :leadId 
                ORDER BY MessageDate DESC 
                LIMIT 50
            ];
            
            // Fetch Notes
            List<Note> notes = [
                SELECT Id, Title, Body, CreatedDate, CreatedBy.Name
                FROM Note 
                WHERE ParentId = :leadId 
                ORDER BY CreatedDate DESC 
                LIMIT 50
            ];
            
            // Fetch Tasks (Call logs, meetings)
            List<Task> tasks = [
                SELECT Id, Subject, Description, ActivityDate, Type, Status,
                       CallType, CallDurationInSeconds, CreatedBy.Name
                FROM Task 
                WHERE WhoId = :leadId AND Type IN ('Call', 'Meeting', 'Follow Up')
                ORDER BY ActivityDate DESC 
                LIMIT 50
            ];
            
            // Fetch Events
            List<Event> events = [
                SELECT Id, Subject, Description, StartDateTime, EndDateTime, Type
                FROM Event 
                WHERE WhoId = :leadId 
                ORDER BY StartDateTime DESC 
                LIMIT 20
            ];
            
            conversationData.put('leadInfo', leadRecord);
            conversationData.put('emails', emails);
            conversationData.put('notes', notes);
            conversationData.put('tasks', tasks);
            conversationData.put('events', events);
            conversationData.put('totalRecords', emails.size() + notes.size() + tasks.size() + events.size());
            
            return JSON.serialize(conversationData);
            
        } catch (Exception e) {
            throw new AuraHandledException('Error fetching conversation data: ' + e.getMessage());
        }
    }
    
    // @AuraEnabled
    // public static void saveSummaryToLead(Id leadId, String summaryContent) {
    //     try {
    //         Lead leadToUpdate = new Lead(
    //             Id = leadId,
    //             AI_Conversation_Summary__c = summaryContent,
    //             Last_Summary_Generated__c = System.now(),
    //             Summary_Status__c = 'Generated'
    //         );
    //         update leadToUpdate;
    //     } catch (Exception e) {
    //         throw new AuraHandledException('Error saving summary: ' + e.getMessage());
    //     }
    // }
    
    // @AuraEnabled
    // public static void saveFeedback(Id leadId, String summaryContent, String rating, String comments) {
    //     try {
    //         Conversation_Summary_Feedback__c feedback = new Conversation_Summary_Feedback__c(
    //             Lead__c = leadId,
    //             Summary_Content__c = summaryContent,
    //             User_Rating__c = rating,
    //             Feedback_Comments__c = comments,
    //             User__c = UserInfo.getUserId(),
    //             Created_Date__c = System.now()
    //         );
    //         insert feedback;
    //     } catch (Exception e) {
    //         throw new AuraHandledException('Error saving feedback: ' + e.getMessage());
    //     }
    // }
    
    // @AuraEnabled
    // public static Lead getLeadSummary(Id leadId) {
    //     try {
    //         return [
    //             SELECT Id, Name, Company, AI_Conversation_Summary__c, 
    //                    Last_Summary_Generated__c, Summary_Status__c
    //             FROM Lead 
    //             WHERE Id = :leadId
    //         ];
    //     } catch (Exception e) {
    //         throw new AuraHandledException('Error fetching lead summary: ' + e.getMessage());
    //     }
    // }
}