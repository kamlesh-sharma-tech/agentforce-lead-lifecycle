public with sharing class SkillRequirementCreator {
    public class RequestWrapper {
        @InvocableVariable(required=true)
        public String jsonString;
    }

    public class ResponseWrapper {
        @InvocableVariable public List<SkillRequirement> srList;
    }

    @InvocableMethod(label='Create Skill Requirements From JSON')
    public static List<ResponseWrapper> createRequirements(List<RequestWrapper> requests) {
        List<ResponseWrapper> responses = new List<ResponseWrapper>();
        Set<String> allSkillNames = new Set<String>();

        // 1️⃣ Collect all skill names from all requests (after cleaning JSON)
        Map<RequestWrapper, Map<String, Object>> requestToParsed = new Map<RequestWrapper, Map<String, Object>>();

        for (RequestWrapper req : requests) {
            try {
                String raw = req.jsonString != null ? req.jsonString.trim() : '';

                if (raw.startsWith('```json')) {
                    raw = raw.substring(7).trim();
                }
                if (raw.endsWith('```')) {
                    raw = raw.substring(0, raw.length() - 3).trim();
                }

                raw = raw.replaceAll('[\\u00A0]', '').trim();

                Map<String, Object> parsed = (Map<String, Object>) JSON.deserializeUntyped(raw);
                requestToParsed.put(req, parsed);

                allSkillNames.addAll(parsed.keySet());
            } catch (Exception e) {
                throw new AuraHandledException('JSON Parser Error: ' + e.getMessage());
            }
        }

        // 2️⃣ Query all required skills once
        Map<String, Skill> skillMap = new Map<String, Skill>();
        if (!allSkillNames.isEmpty()) {
            for (Skill s : [
                SELECT Id, MasterLabel
                FROM Skill
                WHERE MasterLabel IN :allSkillNames
            ]) {
                skillMap.put(s.MasterLabel.toLowerCase(), s);
            }
        }

        // 3️⃣ Build responses per request using the same skillMap
        for (RequestWrapper req : requests) {
            ResponseWrapper res = new ResponseWrapper();
            List<SkillRequirement> srList = new List<SkillRequirement>();

            Map<String, Object> parsed = requestToParsed.get(req);
            if (parsed != null) {
                for (String skillName : parsed.keySet()) {
                    String key = skillName.toLowerCase();
                    if (skillMap.containsKey(key)) {
                        SkillRequirement sr = new SkillRequirement();
                        sr.SkillId = skillMap.get(key).Id;
                        sr.SkillLevel = Integer.valueOf(String.valueOf(parsed.get(skillName)));
                        sr.IsAdditionalSkill = false;
                        srList.add(sr);
                    }
                }
            }

            res.srList = srList;
            responses.add(res);
        }

        return responses;
    }
}