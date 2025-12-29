public with sharing class LeadConversationScoreParser {
    public class ConversationScore {
        @InvocableVariable public Integer communicationScore;
        @InvocableVariable public Integer ethicsScore;
        @InvocableVariable public Integer successVelocityScore;
        @InvocableVariable public String reasoning;
    }
    public class scoreResult {
        @InvocableVariable public Integer commScore;
        @InvocableVariable public Integer ethicScore;
        @InvocableVariable public Integer velocityScore;
        @InvocableVariable public String reasoning;
    }
    @InvocableMethod(label='Conversation Score Parser')
    public static List<scoreResult> parseScore(List<String> jsonString){
        List<scoreResult> srLst = new List<scoreResult>();

        if (jsonString.isEmpty() || String.isBlank(jsonString[0])) {
            return srLst;
        }

        // Clean invalid wrapping like "({ ... })"
        String raw = jsonString[0].trim();
        if (raw.startsWith('(')) {
            raw = raw.substring(1, raw.length() - 1).trim();
        }

        try {
            ConversationScore c = (ConversationScore) JSON.deserialize(raw, ConversationScore.class);
            scoreResult sr = new scoreResult();
            sr.commScore = c.communicationScore;
            sr.ethicScore = c.ethicsScore;
            sr.velocityScore = c.successVelocityScore;
            sr.reasoning = c.reasoning;
            srLst.add(sr);
        } catch (Exception e) {
            System.debug('❌ Failed to parse JSON: ' + e.getMessage());
        }

        return srLst;
    }

}