public with sharing class LeadCommunicationFetcher {
    
    // public class CommData {
    //     @InvocableVariable public String allEmails;
    //     @InvocableVariable public String allCalls;
    // }
    public class LeadActivityOutput {
        @InvocableVariable
        public String communicationJSON;
    }
    
    @InvocableMethod(label='Get Lead Conversation')
    public static List<LeadActivityOutput> getLeadCommunicationData(List<Id> leadIds) {
        List<Object> activities = new List<Object>();
        List<LeadActivityOutput> result = new List<LeadActivityOutput>();
        Map<Id, String> leadIdToEmail = new Map<Id, String>();
        for (Lead l : [SELECT Id, Email FROM Lead WHERE Id IN :leadIds AND Email != null]) {
            leadIdToEmail.put(l.Id, l.Email.toLowerCase());
        }
        List<EmailMessage> emails = [
            SELECT Id, Subject, TextBody, FromAddress, MessageDate, ToAddress, CreatedDate
            FROM EmailMessage
            WHERE FromAddress IN :leadIdToEmail.values()
               OR ToAddress IN :leadIdToEmail.values()
            ORDER BY MessageDate ASC
        ];
        for (EmailMessage em : emails) {
            Map<String, Object> recordMap = new Map<String, Object>();
            recordMap.put('type', 'EmailMessage');
            recordMap.put('Id', em.Id);
            recordMap.put('Subject', em.Subject);
            recordMap.put('FromAddress', em.FromAddress);
            recordMap.put('ToAddress', em.ToAddress);
            recordMap.put('CreatedDate', em.CreatedDate);
            recordMap.put('TextBody', em.TextBody);
            activities.add(recordMap);
        }
        
        // List<String> emailStrings = new List<String>();
        // for (EmailMessage em : emails) {
        //     emailStrings.add(
        //         'Date: ' + String.valueOf(em.MessageDate) +
        //         '\nFrom: ' + em.FromAddress +
        //         '\nSubject: ' + em.Subject +
        //         '\nBody: ' + em.TextBody + '\n---\n'
        //     );
        // }
        // res.allEmails = String.join(emailStrings, '\n\n');
        
        List<Task> tasks = [
            SELECT Id, Subject, Description, ActivityDate, CreatedDate, WhoId, CallType
            FROM Task
            WHERE WhoId IN :leadIds
            ORDER BY ActivityDate ASC
        ];

        for (Task t : tasks) {
            Map<String, Object> recordMap = new Map<String, Object>();
            recordMap.put('type', 'Task');
            recordMap.put('Id', t.Id);
            recordMap.put('Subject', t.Subject);
            recordMap.put('ActivityDate', t.ActivityDate);
            recordMap.put('CreatedDate', t.CreatedDate);
            recordMap.put('Description', t.Description);
            recordMap.put('CallType', t.CallType);
            activities.add(recordMap);
        }

        // Sort by CreatedDate
        activities.sort(new ActivityDateComparator());

        LeadActivityOutput res = new LeadActivityOutput();
        res.communicationJSON = JSON.serialize(activities);
        result.add(res);

        return result;
        // List<String> callStrings = new List<String>();
        // for (Task c : calls) {
        //     callStrings.add(
        //         'Date: ' + String.valueOf(c.ActivityDate) +
        //         '\nSubject: ' + c.Subject +
        //         '\nDescription: ' + c.Description + '\n---\n'
        //     );
        // }
        // res.allCalls = String.join(callStrings, '\n\n');
        // result.add(res);
        // return result;
    }

        // Comparator
    public class ActivityDateComparator implements System.Comparator<Object> {
        public Integer compare(Object a, Object b) {
            Map<String, Object> m1 = (Map<String, Object>)a;
            Map<String, Object> m2 = (Map<String, Object>)b;
            Datetime d1 = (Datetime)m1.get('CreatedDate');
            Datetime d2 = (Datetime)m2.get('CreatedDate');
            if (d1 == d2) return 0;
            return d1 < d2 ? -1 : 1;
        }
    }
}