public class LeadNoteService {

    public class LeadNoteWrapper {
        @InvocableVariable public String title;
        @InvocableVariable public String textPreview;
    }

    @InvocableMethod(label='Fetch Lead Manual Notes' description='Fetch Lead manual notes')
    public static List<LeadNoteWrapper> getLeadNotes(List<String> leadId) {
        List<LeadNoteWrapper> results = new List<LeadNoteWrapper>();

        List<ContentDocumentLink> links = [
            SELECT ContentDocumentId
            FROM ContentDocumentLink
            WHERE LinkedEntityId = :leadId
        ];

        if (links.isEmpty()) {
            return results;
        }

        Set<Id> docIds = new Set<Id>();
        for (ContentDocumentLink cdl : links) {
            docIds.add(cdl.ContentDocumentId);
        }

        List<ContentVersion> versions = [
            SELECT Title, TextPreview, ContentDocumentId, VersionNumber
            FROM ContentVersion
            WHERE ContentDocumentId IN :docIds
            ORDER BY ContentDocumentId, VersionNumber DESC
        ];

        Set<Id> processed = new Set<Id>();
        for (ContentVersion cv : versions) {
            if (!processed.contains(cv.ContentDocumentId)) {
                LeadNoteWrapper w = new LeadNoteWrapper();
                w.title = cv.Title;
                w.textPreview = cv.TextPreview;
                results.add(w);
                processed.add(cv.ContentDocumentId);
            }
        }

        return results;
    }
}