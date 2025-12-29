public with sharing class LeadEmailController {
    @AuraEnabled(cacheable=false)
    public static String getWelcomeEmail(String leadId){
        if(String.isBlank(leadId)){
            throw new AuraHandledException('lead id is required');
        }

        Lead ld = [
            SELECT Id, Name, Company, Title, Email, Phone
            FROM Lead WHERE Id =: leadId
            LIMIT 1
        ];

        Map<String, Object> ctx = new Map<String, Object>{
            'name'    => ld.Name,
            'company'   => ld.Company,
            'title' => ld.Title,
            'email'   => ld.Email,
            'phone'=> ld.Phone
        };
        String leadContextJson = JSON.serialize(ctx);

        ConnectApi.EinsteinPromptTemplateGenerationsInput genIn =
            new ConnectApi.EinsteinPromptTemplateGenerationsInput();

        Map<String, ConnectApi.WrappedValue> inputParams = new Map<String, ConnectApi.WrappedValue>();
        ConnectApi.WrappedValue v = new ConnectApi.WrappedValue();
        v.value = leadContextJson;
        inputParams.put('Input:Lead_JSON', v);

        genIn.inputParams = inputParams;
        genIn.isPreview = false;
        genIn.additionalConfig = new ConnectApi.EinsteinLlmAdditionalConfigInput();
        genIn.additionalConfig.numGenerations = 1;

        try {
            ConnectApi.EinsteinPromptTemplateGenerationsRepresentation out =
                ConnectApi.EinsteinLLM.generateMessagesForPromptTemplate(
                    'Lead_Welcome_Email_Template',
                    genIn
                );

            String jsonResponse= out.generations[0].text;

            return (out.generations != null && !out.generations.isEmpty())
                ? (jsonResponse != null ? jsonResponse : '')
                : '';
        } catch (Exception ex) {
            System.debug('Prompt Template invoke failed: ' + ex.getMessage());
            return '';
        }

    }
}