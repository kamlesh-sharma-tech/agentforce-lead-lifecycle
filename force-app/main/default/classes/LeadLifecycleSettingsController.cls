/**
* @File Name : LeadLifecycleSettingsController.cls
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

public class LeadLifecycleSettingsController {
	@AuraEnabled(cacheable=true)
    public static Lead_Lifecycle_Integration_Manager__c getSettings() {
        List<Lead_Lifecycle_Integration_Manager__c> setting = [
            SELECT Id, Data_Quality_Insights_Source__c, Email_Sentiments_Insights_Source__c, Email_Summary_Insights_Source__c
            FROM Lead_Lifecycle_Integration_Manager__c
			WHERE SetupOwnerId = :UserInfo.getOrganizationId()
            LIMIT 1
        ];
        if(!setting.isEmpty()){
			return setting[0];
		}
		return new Lead_Lifecycle_Integration_Manager__c();
    }

	@AuraEnabled
    public static Lead_Lifecycle_Integration_Manager__c saveSettings(Lead_Lifecycle_Integration_Manager__c setting) {
		setting.SetupOwnerId = UserInfo.getOrganizationId();
        if (setting.Id != null) {
            update setting;
        } else {
            insert setting;
        }
        return setting;
    }
}