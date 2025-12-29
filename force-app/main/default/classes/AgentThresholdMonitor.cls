global class AgentThresholdMonitor implements Schedulable {

    global void execute(SchedulableContext sc) {
        Date today = Date.today().addDays(-1); // Monitor yesterday
        DateTime startOfDay = DateTime.newInstance(today, Time.newInstance(0, 0, 0, 0));
        DateTime endOfDay = DateTime.newInstance(today.addDays(1), Time.newInstance(0, 0, 0, 0));

        AggregateResult[] results = [
            SELECT Agent_Used__c, User_ID__c,
                   COUNT(Id) callCount,
                   SUM(Cost_Number__c) totalCost
            FROM Agent_Activity_Log__c
            WHERE Timestamp__c >= :startOfDay AND Timestamp__c < :endOfDay
            GROUP BY Agent_Used__c, User_ID__c
        ];

        Map<String, Agent_Usage__mdt> thresholds = new Map<String, Agent_Usage__mdt>();
        for (Agent_Usage__mdt t : [SELECT Agent_Name__c, Daily_call_count__c, Daily_cost_limit__c FROM Agent_Usage__mdt]) {
            thresholds.put(t.Agent_Name__c, t);
        }

        for (AggregateResult r : results) {
            String agent = (String) r.get('Agent_Used__c');
            String userId = (String) r.get('User_ID__c');
            Integer calls = (Integer) r.get('callCount');
            Decimal cost = (Decimal) r.get('totalCost');

            if (thresholds.containsKey(agent)) {
                Agent_Usage__mdt limitRec = thresholds.get(agent);
                Boolean isCallExceeded = calls > limitRec.Daily_call_count__c;
                Boolean isCostExceeded = cost > limitRec.Daily_cost_limit__c;

                if (isCallExceeded || isCostExceeded) {
                    String msg = 'Agent Activity Alert\nAgent: ' + agent +
                                 '\nUser: ' + userId +
                                 '\nCalls: ' + calls +
                                 '\nCost: $' + cost +
                                 '\nDate: ' + today;

                    sendEmailAlert(userId, msg);
                }
            }
        }
    }

    private void sendEmailAlert(String userId, String message) {
        User u = [SELECT Email FROM User WHERE Id = :userId LIMIT 1];

        Messaging.SingleEmailMessage mail = new Messaging.SingleEmailMessage();
        mail.setToAddresses(new String[] { u.Email });
        mail.setSubject('⚠️ Agent Usage Exceeded');
        mail.setPlainTextBody(message);

        Messaging.sendEmail(new Messaging.SingleEmailMessage[] { mail });
    }
}