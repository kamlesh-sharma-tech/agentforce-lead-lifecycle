import { LightningElement,wire,track } from 'lwc';
import getWelcomeEmail from '@salesforce/apex/LeadEmailController.getWelcomeEmail';
import { NavigationMixin } from 'lightning/navigation';
import { encodeDefaultFieldValues } from 'lightning/pageReferenceUtils';
import { CurrentPageReference } from 'lightning/navigation';
import { CloseActionScreenEvent } from 'lightning/actions';

export default class InitiateConversation extends NavigationMixin(LightningElement) {
    recordId;
    emailSubject = '';
    emailBody = '';
    // @track isLoading = false;

    @wire(CurrentPageReference)
        getStateParameters(currentPageReference) {
            if (currentPageReference?.state?.recordId) {
                this.recordId = currentPageReference.state.recordId;
                this.fetchEmail();
            }
        }

    async fetchEmail() {
        // this.isLoading = true;
        try {
            const result = await getWelcomeEmail({ leadId: this.recordId });
            if (result) {
                this.formatData(result);
                this.callComposer();
            }
        } catch (error) {
            console.error('Error fetching email:', error);
        }
    }

    formatData(data){
        try{
            let raw = data.replace(/```json/g, '')
            .replace(/```/g, '')
            .replace(/\u00A0/g, ' ')   
            .replace(/[“”]/g, '"')     
            .trim();

            const parsed = JSON.parse(raw);
            this.emailSubject = parsed.Subject || '';
            this.emailBody = parsed.Body || '';
        }catch(error){
            console.error('error parsing data->>', error.message);
        }
    }

    callComposer(){
        this.dispatchEvent(new CloseActionScreenEvent());

        const pageReference = {
            type: 'standard__quickAction',
            attributes: {
                apiName: 'Global.SendEmail'
            },
            state: {
                recordId: this.recordId,
                defaultFieldValues: encodeDefaultFieldValues({
                    Subject: this.emailSubject,
                    HtmlBody: this.emailBody
                })
            }
        };
        this[NavigationMixin.Navigate](pageReference);
    }
}