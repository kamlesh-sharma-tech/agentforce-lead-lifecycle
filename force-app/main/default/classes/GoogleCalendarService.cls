/**
* @File Name : GoogleCalendarService.cls
* @Description :
* @Author :
* @Last Modified By :
* @Last Modified On : August 28, 2025
* @Modification Log :
*==============================================================================
* Ver | Date | Author | Modification
*==============================================================================
* 1.0 | August 28, 2025 |   | Initial Version
**/

public class GoogleCalendarService {
	 public class MeetingResponse {
        public String eventId;
        public String meetLink;
        public Datetime startTime;
        public Datetime endTime;
        public String title;
        public String description;
    }

    @AuraEnabled
    public static MeetingResponse scheduleMeeting(List<String> attendeeEmails, Datetime startTime, Integer durationMinutes, String title, String description) {
        HttpRequest req = new HttpRequest();
        req.setEndpoint('callout:GoogleCalendar/calendars/primary/events?conferenceDataVersion=1&sendUpdates=all');
        req.setMethod('POST');
        req.setHeader('Content-Type', 'application/json');

        Datetime endTime = startTime.addMinutes(durationMinutes);

        List<Object> attendeesList = new List<Object>();
        for (String email : attendeeEmails) {
            attendeesList.add(new Map<String, String>{ 'email' => email });
        }

        Map<String, Object> eventPayload = new Map<String, Object>{
            'summary' => title,
            'description' => description,
            'start' => new Map<String, String>{ 'dateTime' => startTime.formatGmt('yyyy-MM-dd\'T\'HH:mm:ss\'Z\'') },
            'end' => new Map<String, String>{ 'dateTime' => endTime.formatGmt('yyyy-MM-dd\'T\'HH:mm:ss\'Z\'') },
            'attendees' => attendeesList,
            'conferenceData' => new Map<String, Object>{
                'createRequest' => new Map<String, Object>{
                    'requestId' => String.valueOf(Crypto.getRandomLong()),
                    'conferenceSolutionKey' => new Map<String, String>{ 'type' => 'hangoutsMeet' }
                }
            }
        };

        req.setBody(JSON.serialize(eventPayload));
        req.setTimeout(60000);

        System.debug('Auth Header: ' + req.getHeader('Authorization'));
        System.debug('Content-Type: ' + req.getHeader('Content-Type'));

        Http http = new Http();
        HttpResponse res = http.send(req);

        if (res.getStatusCode() == 200 || res.getStatusCode() == 201) {
            Map<String, Object> responseMap = (Map<String, Object>) JSON.deserializeUntyped(res.getBody());
			MeetingResponse result = new MeetingResponse();
            result.eventId = (String) responseMap.get('id');
            result.startTime = startTime;
            result.endTime = endTime;
            result.title = title;
            result.description = description;
			return result;
        } else {
            throw new CalloutException('Meeting creation failed: ' + res.getBody());
        }
    }
}