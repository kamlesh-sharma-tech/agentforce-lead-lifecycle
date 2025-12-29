public without sharing class TaskController {

    public class taskWrapper {
        @AuraEnabled
        public String recordId {get;set;}
        @AuraEnabled
        public DateTime followUpTime {get;set;}
        @AuraEnabled
        public String subject {get;set;}
    }

    public class Template {
        @AuraEnabled
        public String htmlBody {get;set;}
        @AuraEnabled
        public String subject {get;set;}
    }

    @AuraEnabled(cacheable=true)
    public static List<String> getTaskSubjectValues() {
        List<String> values = new List<String>();

        Schema.DescribeFieldResult fieldResult = Task.Subject.getDescribe();

        for (Schema.PicklistEntry entry : fieldResult.getPicklistValues()) {
            values.add(entry.getLabel());
        }

        return values;
    }

    @AuraEnabled
    public static void saveTask(taskWrapper wrapper) {
        Task t = new Task();
        t.WhoId = wrapper.recordId;
        t.OwnerId = UserInfo.getUserId();
        t.Subject = wrapper.subject;
        t.Follow_Up_Time__c = wrapper.followUpTime;

        insert t;
    }

    @AuraEnabled
    public static Template sendAvailabilityEmail(Id recordId, String slotsJson) {
        Template template = new Template();
        String slotHtml = '<ul>';

        List<Object> slots = (List<Object>) JSON.deserializeUntyped(slotsJson);
        for (Object slotObj : slots) {
            Map<String,Object> slot = (Map<String,Object>) slotObj;
            String dateVal = (String) slot.get('date');
            String timeVal = (String) slot.get('time');
            slotHtml += '<li>' + dateVal + ' – ' + timeVal + '</li>';
        }

        slotHtml += '</ul>';
        Lead l = [SELECT Id, Dynamic_Slots__c FROM Lead WHERE Id = :recordId LIMIT 1];
        l.Dynamic_Slots__c = slotHtml;
        update l;

        Messaging.SingleEmailMessage email = new Messaging.SingleEmailMessage();
        EmailTemplate et = [SELECT Id, DeveloperName from EmailTemplate WHERE DeveloperName = 'Follow_Up_Schedule_Availability_Template' LIMIT 1];
        Messaging.SingleEmailMessage renderedEmails = Messaging.renderStoredEmailTemplate(
            et.Id,
            recordId,
            null
        );
        email = renderedEmails;
        //String htmlBody = email.getHtmlBody();

        //htmlBody = htmlBody.replace('{!Dynamic_Slots}', slotHtml);
        template.htmlBody = email.getHtmlBody();//htmlBody.replace('{!Dynamic_Slots}', slotHtml);
        template.subject = email.getSubject();
        return template;
    }

}