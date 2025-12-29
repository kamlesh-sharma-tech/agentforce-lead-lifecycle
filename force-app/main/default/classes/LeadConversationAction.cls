global with sharing class LeadConversationAction {
    
    @InvocableMethod(label='Get Lead Conversation History')
    public static List<String> fetchLeadConversations(List<Id> leadIds) {
        List<String> summaries = new List<String>();

        for (Id leadId : leadIds) {
            String result = '';
            
            List<EmailMessage> emails = [
                SELECT Subject, TextBody 
                FROM EmailMessage 
                WHERE RelatedToId = :leadId
                ORDER BY CreatedDate DESC
            ];
            
            List<Task> tasks = [
                SELECT Subject, Description, Type 
                FROM Task 
                WHERE WhoId = :leadId
                AND (Type = 'Call' OR Type = 'Note')
                ORDER BY CreatedDate DESC
            ];

            for (EmailMessage e : emails) {
                result += 'Email: ' + e.Subject + '\n' + e.TextBody + '\n\n';
            }
            for (Task t : tasks) {
                result += t.Type + ': ' + t.Subject + '\n' + t.Description + '\n\n';
            }

            summaries.add(result);
        }

        return summaries;
    }

    // 👇 Add this for Anonymous testing
    public static void testFetchLeadConversation(Id leadId) {
        System.debug('method called->>>>>');
        List<Id> leadIds = new List<Id>{ leadId };
        List<String> results = fetchLeadConversations(leadIds);
        System.debug('AI Summary Text: \n' + results[0]);
    }
}