import { LightningElement,api,track,wire } from 'lwc';
import getEmailSummary from '@salesforce/apex/LeadEmailSummaryController.getEmailSummary';
import getAllSummary from '@salesforce/apex/LeadEmailSummaryController.getAllSummary';
import getStoredEmailSummary from '@salesforce/apex/LeadEmailSummaryController.getStoredEmailSummary';
import getFollowUpEmail from '@salesforce/apex/LeadEmailSummaryController.getFollowUpEmail';
import generateFollowUpDraft from '@salesforce/apex/LeadEmailSummaryController.generateFollowUpDraft';
import runActionFlow from '@salesforce/apex/LeadEmailSummaryController.runActionFlow';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { NavigationMixin } from 'lightning/navigation';
import { encodeDefaultFieldValues } from 'lightning/pageReferenceUtils';

export default class ConversationInsights extends NavigationMixin(LightningElement) {

    @api recordId;
    @track isLoading = false;
    @track summary = [];
    @track emailSummary;
    @track nextSteps = [];  
    @track jsonData;
    @track intent = 'Neutral';
    @track selectedDraftOption = 'agent';
    emailSubject = '';
    emailBody = '';
    showTaskModal = false;
    showMeetingModal = false;
    showChoiceModal = false;
    @track showReply = false;

    get draftOptions() {
        return [
            { label: 'Draft with Agent', value: 'agent' },
            { label: 'Draft yourself', value: 'self' }
        ];
    }

    get hasEmail(){
        return this.emailSummary && this.emailSummary !== null;
    }

    get hasNextSteps() {
        return Array.isArray(this.nextSteps) && this.nextSteps.length > 0;
    }

    get handleFollowUpEmailBtn(){
        return this.emailSubject === '';
    }

    handleDraftOptionChange(event) {
        this.selectedDraftOption = event.detail.value;
    }

    async handleDraftContinue() {
        if (this.selectedDraftOption === 'agent') {
            await this.handleDraftWithAgent();
        } else {
            this.handleDraftYourself();
        }
    }

    connectedCallback() {
        this.loadSummaryFromLead();
        // this.loadFollowUpEmail();
    }

    loadSummaryFromLead() {
        getStoredEmailSummary({ leadId: this.recordId })
            .then(result => {
                if (result && result.trim() !== '' && result !== 'null') {
                    if (result.includes('"summary":') || result.includes('"suggested_actions":')) {
                        this.formatLlmData(result);
                    } else {
                        this.formatData(result);
                    }
                } else {
                    this.emailSummary = '';
                    this.nextSteps = [];
                    this.intent = 'Neutral';
                }
            })
            .catch(error => {
                console.error('Error loading summary from Lead', error);
            });
    }


    async handleSummarizeEmailSummary(){
        await this.loadEmailData();
    }

    async loadEmailData(){
        this.isLoading = true;
        try{
            const aiResponse =  await getEmailSummary({ leadId: this.recordId});
            console.log('summarize email response->>>', aiResponse);

            if (!aiResponse || aiResponse.trim() === '' || aiResponse === 'null' || aiResponse === null) {
                this.emailSummary = '';
                this.nextSteps = [];
                this.showToast('Warning', 'There are no email conversations yet.', 'warning');
                return;
            }

            if(aiResponse.includes('"summary":') || aiResponse.includes('"suggested_actions":')){
                this.formatLlmData(aiResponse);
            } else {
                this.formatData(aiResponse);
            }

        }catch(e){
            console.error('Error fetching AI data', JSON.stringify(e));
        } finally{
            this.isLoading = false;
        }
    }

    async handleSummarizeAllSummary(){
        await this.loadAllData();
    }

    async loadAllData(){
        this.isLoading = true;
        try{
            const aiResponse =  await getAllSummary({ leadId: this.recordId});

            if (!aiResponse || aiResponse.trim() === '' || aiResponse === 'null' || aiResponse === null) {
                this.emailSummary = '';
                this.nextSteps = [];
                this.showToast('Warning', 'There are no email conversations yet.', 'warning');
                return;
            }

            if(aiResponse.includes('"summary":') || aiResponse.includes('"suggested_actions":')){
                this.formatLlmData(aiResponse);
            } else {
                this.formatData(aiResponse);
            }

        }catch(e){
            console.log('Error fetching data:',e?.body?.message || e);
        } finally{
            this.isLoading = false;
        }
    }

    formatData(data){
        let raw = data.replace(/```json/g, '')
            .replace(/```/g, '')
            .replace(/\u00A0/g, ' ')   
            .replace(/[“”]/g, '"')     
            .trim();
        let parsed = raw;

        try{
            parsed = JSON.parse(raw);
            this.emailSummary = parsed.emailSummary;

            let keywords = ['Follow up task', 'Schedule a meeting', 'Follow up email', 'Convert lead', 'Send case study'];

            this.nextSteps = parsed.nextSteps.map(action => {
                let lowerAction = action.toLowerCase();
                let match = keywords.find(keyword => lowerAction.startsWith(keyword.toLowerCase()));
                return match || null;
            }).filter(Boolean);

            // this.nextSteps = parsed.nextSteps || [];
            
        }catch(error){
            console.error('error parsing data:',error.message);
            this.emailSummary = '';
            this.nextSteps = '';
        }
    }

    formatLlmData(data) {
        try {
            let parsedData;
            if (typeof data === 'string') {
                try {
                    parsedData = JSON.parse(data);
                } catch (parseError) {
                    console.error('Failed to parse JSON string:', parseError);
                    parsedData = data;
                }
            } else {
                parsedData = data;
            }

            this.jsonData = parsedData || {};

            if (parsedData && parsedData.summary) {
                if (Array.isArray(parsedData.summary)) {
                    this.emailSummary = parsedData.summary.map(line => {
                        if (!line) return '';
                        
                        const trimmedLine = line.trim();
                        
                        if (trimmedLine.startsWith('- ') && trimmedLine.endsWith(':')) {
                            return `<p><strong>${trimmedLine.replace('- ', '')}</strong></p>`;
                        }
                        else if (trimmedLine.startsWith('- ')) {
                            return `<p style="margin-left: 20px;">&bull; ${trimmedLine.replace('- ', '')}</p>`;
                        }
                        else {
                            return `<p style="margin-left: 20px;">${trimmedLine}</p>`;
                        }
                    }).join('');
                } else {
                    this.emailSummary = `<p>${parsedData.summary}</p>`;
                }
            } else {
                this.emailSummary = '';
            }

            let keywords = ['Follow up task', 'Schedule a meeting', 'Follow up email', 'Convert lead'];

            this.nextSteps = parsedData.suggested_actions.map(action => {
                let lowerAction = action.toLowerCase();
                let match = keywords.find(keyword => lowerAction.startsWith(keyword.toLowerCase()));
                return match || null;
            }).filter(Boolean);

            // this.nextSteps = parsedData.suggested_actions || [];

            this.emailSummary = this.emailSummary;
            this.nextSteps = [...this.nextSteps];
            this.jsonData = {...this.jsonData};

        } catch (error) {
            console.error('Error in formatSummaryData:', error);
            this.emailSummary = 'Error formatting summary data';
            this.nextSteps = [];
            this.jsonData = {};
            this.showToast('Error', 'Failed to format summary data', 'error');
        }
    }

    loadFollowUpEmail() {
        this.isLoading = true;
        getFollowUpEmail({ leadId: this.recordId })
            .then(result => {
                if(result && result.trim() !== '' && result !== 'null'){
                    this.formatFollowUpEmailData(result);
                    this.showReply = true;
                }else{
                    this.emailSubject = '';
                    this.emailBody = '';
                    this.showReply = false;
                    this.showToast('Warning', 'There are no email conversations yet.', 'warning');
                }
            })
            .catch(error => {
                console.error('Error fetching follow-up email: ', error);
                this.emailSubject = '';
                this.emailBody = '';
                this.showReply = false;
            })
            .finally(() => {
                this.isLoading = false;
            });
    }
    formatFollowUpEmailData(data) {
        let raw = data.replace(/```json/g, '')
            .replace(/```/g, '')
            .replace(/\u00A0/g, ' ')   
            .replace(/[“”]/g, '"')     
            .trim();
        let parsed = raw;
        try {
            parsed = JSON.parse(raw);

            this.emailSubject = parsed.Subject;
            this.emailBody = parsed.Body;
        } catch (error) {
            console.error('Error parsing leadScoreData:', error);
            this.error = 'Error formatting response data';
            this.emailSubject = '';
            this.emailBody = '';
        }
    }  

    async handleDraftWithAgent(){
        this.showChoiceModal = false;
        this.isLoading = true;
        try{
            const response = await generateFollowUpDraft({ leadId: this.recordId });
            let raw = response.replace(/\s+/g, ' ');
            let parsed;
            try{
                parsed = JSON.parse(raw); 

                const pageReference = {
                type: 'standard__quickAction',
                attributes: {
                    apiName: 'Global.SendEmail'
                },
                state: {
                    recordId: this.recordId,
                    defaultFieldValues: encodeDefaultFieldValues({
                        Subject: parsed.subject,
                        HtmlBody: parsed.body
                    })
                }
            };
            this[NavigationMixin.Navigate](pageReference);
            }catch(err){
                console.error('Invalid Ai response json:', aiResponse);
                parsed = [];
            }
        }catch(e){
            console.log('Error fetching data:',e?.body?.message || e);
        }finally{
            this.isLoading = false;
        }
    }

    handleDraftYourself(){
        this.showChoiceModal = false;
        const pageReference = {
            type: 'standard__quickAction',
            attributes: {
                apiName: 'Global.SendEmail'
            },
            state: {
                recordId: this.recordId,
                defaultFieldValues: encodeDefaultFieldValues({
                    Subject: '',
                    HtmlBody: ''
                })
            }
        };
        this[NavigationMixin.Navigate](pageReference);
    }

    openNewTaskModal() {
        const defaults = encodeDefaultFieldValues({
            WhoId: this.recordId,                
            Subject: 'Follow up on recent emails',
            Status: 'Not Started',
            Priority: 'Normal',
            ActivityDate: new Date().toISOString().slice(0, 10)
        });

        this[NavigationMixin.Navigate]({
            type: 'standard__objectPage',
            attributes: { objectApiName: 'Task', actionName: 'new' },
            state: { defaultFieldValues: defaults, nooverride: '1' }
        });
    }

    handleNextStepClick(e){
        const action = e.currentTarget.dataset.step || e.target.title;
        if (action === 'Follow up task') {
            this.openNewTaskModal();
            return;
        }
        if (action === 'Schedule a meeting'){
            this.showMeetingModal = true;
        }
        if (action === 'Follow up email'){
            this.showChoiceModal = true;
        }
    }

    handleActionClick(event) {
        const actionLabel = event.target.dataset.label;

        runActionFlow({ actionLabel: actionLabel, leadId: this.recordId })
            .then(() => {
                console.log('Flow executed for action:', actionLabel);
            })
            .catch(error => {
                console.error(error.message);
            });
    }

    closeMeetingModal(){
        this.showMeetingModal = false;
    }

    closeChoice(){
        this.showChoiceModal = false;
    }

    handleFollowUpEmail() {
        // if (!this.followUpEmail) {
        //     this.showToast('Error', 'Follow-up email not available yet.', 'error');
        //     return;
        // }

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

    showToast(title, message, variant) {
        const evt = new ShowToastEvent({
            title: title,
            message: message,
            variant: variant,
        });
        this.dispatchEvent(evt);
    }


}