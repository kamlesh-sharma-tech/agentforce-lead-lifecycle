import { LightningElement, track } from 'lwc';
import getSettings from '@salesforce/apex/LeadLifecycleSettingsController.getSettings';
import saveSettings from '@salesforce/apex/LeadLifecycleSettingsController.saveSettings';
import OPTIONS from '@salesforce/label/c.Lead_Lifecycle_Integration_Source';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
export default class LeadLifecycleSettings extends LightningElement {
    @track dataQualityOptions = [];
    @track emailSentimentOptions = [];
    @track selectedDataQuality = '';
    @track selectedEmailSentiment = '';
    @track selectedEmailSummary = '';
    @track recordId;

    connectedCallback() {
        this.Options = OPTIONS.split(',').map(val => ({ label: val, value: val }));
        this.loadSettings();
    }

    async loadSettings() {
        try {
            const setting = await getSettings();
            if (setting) {
                this.recordId = setting.Id;
                this.selectedDataQuality = setting.Data_Quality_Insights_Source__c;
                this.selectedEmailSentiment = setting.Email_Sentiments_Insights_Source__c;
                this.selectedEmailSummary = setting.Email_Summary_Insights_Source__c;
            }
        } catch (error) {
            console.error(error);
        }
    }

    handleDataQualityChange(event) {
        this.selectedDataQuality = event.detail.value;
    }

    handleEmailSentimentChange(event) {
        this.selectedEmailSentiment = event.detail.value;
    }

    handleEmailSummaryChange(event){
        this.selectedEmailSummary = event.detail.value;
    }

    handleSave() {
        const settingRec = {
            Id: this.recordId,
            Data_Quality_Insights_Source__c: this.selectedDataQuality,
            Email_Sentiments_Insights_Source__c: this.selectedEmailSentiment,
            Email_Summary_Insights_Source__c: this.selectedEmailSummary
        };

        console.log(
            'Saving settings:',
            settingRec);

        saveSettings({ setting: settingRec })
            .then(() => {
                this.showToast('Success', 'Settings saved successfully', 'success');
            })
            .catch(error => {
                this.showToast('Error', error.body?.message, 'error');
            });
    }

    handleCancel() {
        this.loadSettings();
    }

    showToast(title, message, variant) {
        this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
    }
}