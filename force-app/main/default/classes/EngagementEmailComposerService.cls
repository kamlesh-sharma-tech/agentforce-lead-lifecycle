public with sharing class EngagementEmailComposerService {

    @AuraEnabled(cacheable=false)
    public static String composeEngagementEmail(Id leadId, String selectedResourcesJson) {
        System.debug('inside componse engagement email->>>');

        System.debug('selected resources json->>' + selectedResourcesJson);

        Lead ld = [
            SELECT Id, Name, Email, Company, Title, Industry
            FROM Lead WHERE Id = :leadId
            LIMIT 1
        ];

        Map<String, Object> ctx = new Map<String, Object>{
            'leadId'  => (String)leadId,
            'name'    => ld.Name,
            'email'   => ld.Email,
            'company' => ld.Company,
            'title'   => ld.Title,
            'industry'=> ld.Industry
        };
        String leadContextJson = JSON.serialize(ctx);

        ConnectApi.EinsteinPromptTemplateGenerationsInput genIn =
            new ConnectApi.EinsteinPromptTemplateGenerationsInput();

        Map<String, ConnectApi.WrappedValue> inputParams = new Map<String, ConnectApi.WrappedValue>();

        ConnectApi.WrappedValue sel = new ConnectApi.WrappedValue();
        sel.value = selectedResourcesJson; 
        inputParams.put('Input:Resources_JSON', sel);

        ConnectApi.WrappedValue lctx = new ConnectApi.WrappedValue();
        lctx.value = leadContextJson;
        inputParams.put('Input:Lead_Context_JSON', lctx);

        genIn.inputParams = inputParams;
        genIn.isPreview = false;
        genIn.additionalConfig = new ConnectApi.EinsteinLlmAdditionalConfigInput();
        genIn.additionalConfig.numGenerations = 1;

        ConnectApi.EinsteinPromptTemplateGenerationsRepresentation out;
        try {
            out = ConnectApi.EinsteinLLM.generateMessagesForPromptTemplate(
                'Compose_Engagement_Resource_Email',
                genIn
            );
        } catch (Exception ex) {
            System.debug('Compose prompt failed: ' + ex.getMessage());
            throw new AuraHandledException('Email compose failed.');
        }

        String txt = (out.generations != null && !out.generations.isEmpty())
            ? out.generations[0].text : '';

            System.debug('txt message->>>' + txt);

        return txt != null ? txt : '';
    }
}