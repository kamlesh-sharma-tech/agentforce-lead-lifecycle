import { LightningElement, api, track, wire } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import { encodeDefaultFieldValues } from 'lightning/pageReferenceUtils';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import getEngagementInsights from '@salesforce/apex/EngagementInteractionFetcher.getLeadEngagementInsights';
import composeEngagementEmail from '@salesforce/apex/EngagementEmailComposerService.composeEngagementEmail';
import getContentRecommendedInsight from '@salesforce/apex/EngagementInteractionFetcher.getStoredContentRecommendedInsight';

export default class EngagementRecommendation extends NavigationMixin(LightningElement) {
    @api recordId;
    @track rows = [];
    @track selectAll = false;
    @track selectedCheckboxes = new Set();
    @track isLoading = false;

    connectedCallback() {
        this.loadInitialData();
    }

    loadInitialData() {
        getContentRecommendedInsight({ leadId: this.recordId })
            .then(result => {
                if(!result || result.trim() === '' || result === 'null' || result === null){
                    this.rows = [];
                }else{
                    this.formatData(result);
                }
            })
            .catch(error => {
                this.error = error;
                console.error('Error loading data:', this.error);
            });
    }

    async handleRefreshRecommendation(){
        await this.loadData();
    }

    async loadData() {
        this.isLoading = true;
        try{
            const aiResponse =  await getEngagementInsights({ leadId: this.recordId});

            if(!aiResponse || aiResponse.trim() === '' || aiResponse === 'null' || aiResponse === null){
                this.rows = [];
                this.showToast('Warning', 'There are no interactions yet.', 'warning');
            }else{
                this.formatData(aiResponse);
            }
        }catch(e){
            console.log('Error fetching data:',e?.body?.message || e);
        } finally{
            this.isLoading = false;
        }

    }

    formatData(data){
        let raw = data.replace(/\s+/g, ' ');

        let parsed;
        try{
            parsed = JSON.parse(raw); 
        }catch(err){
            console.error('Invalid Ai response json:', data);
            parsed = [];
        }

        this.rows = parsed.map((item, index) => {
            return {
                id: index + 1, 
                actionType: item.actionType || '',
                clickedLink: item.clickedLink || '',
                webinarName: item.webinarName || '',
                blogTitle: item.blogTitle || '',
                knowledgeArticleTitle: item.knowledgeArticleTitle || '',
                knowledgeArticleLink: item.knowledgeArticleLink || ''
            };
        });
    }

     handleSelectAll(event) {
        this.selectAll = event.target.checked;
        this.selectedCheckboxes.clear();

        this.template.querySelectorAll('lightning-input[data-id]').forEach(checkbox => {
            checkbox.checked = this.selectAll;
            if (this.selectAll) {
                this.selectedCheckboxes.add(checkbox.dataset.id);
            }
        });

        this.selectedCheckboxes = new Set(this.selectedCheckboxes);
    }

    handleCheckboxChange(event) {
        const field = event.target.dataset.id;
        if (event.target.checked) {
            this.selectedCheckboxes.add(field);
        } else {
            this.selectedCheckboxes.delete(field);
        }
        this.selectedCheckboxes = new Set(this.selectedCheckboxes);
    }

    buildSelectedResourcesJson(selectedIds) {
        const payload = this.rows
            .filter(r => selectedIds.has(String(r.id)))
            .map(r => {
            const base = { actionType: r.actionType || '' };
            if (r.clickedLink) base.clickedLink = r.clickedLink;
            if (r.webinarName) base.webinarName = r.webinarName;
            if (r.blogTitle)  base.blogTitle  = r.blogTitle;
            if (r.knowledgeArticleLink) base.knowledgeArticleLink = r.knowledgeArticleLink;
            if (r.knowledgeArticleTitle) base.knowledgeArticleTitle = r.knowledgeArticleTitle;
            return base;
            });
        return JSON.stringify(payload);
    }

    openEmailComposer(subject, htmlBody) {
        const defaultValues = encodeDefaultFieldValues({
            Subject: subject,
            HtmlBody: htmlBody
        });

        const pageReference = {
            type: 'standard__quickAction',
            attributes: {
                apiName: 'Global.SendEmail'
            },
            state: {
                recordId: this.recordId,
                defaultFieldValues: defaultValues
            }
        };
        this[NavigationMixin.Navigate](pageReference);
    }

    async handleShareSelected() {
        if (this.selectedCheckboxes.size === 0) return;
        this.isLoading = true;
        try {
            const selJson = this.buildSelectedResourcesJson(this.selectedCheckboxes);
            const response = await composeEngagementEmail({ leadId: this.recordId, selectedResourcesJson: selJson });

            let raw = response.replace(/\s+/g, ' ');
            let parsed;
            try{
                parsed = JSON.parse(raw);
            }catch(e){
                console.error('error getting response->>>',e?.body?.message);
            }

            this.openEmailComposer(parsed.Subject, parsed.Body);
        } catch (e) {
            console.error('error getting response', e?.body?.message);
        } finally {
            this.isLoading = false;
        }
    }

    async handleShareSingle(e) {
        const id = String(e.target.dataset.id);
        const set = new Set([id]);
        this.isLoading = true;
        try {
            const selJson = this.buildSelectedResourcesJson(set);
            const response = await composeEngagementEmail({ leadId: this.recordId, selectedResourcesJson: selJson });

            let raw = response.replace(/\s+/g, ' ');
            let parsed;
            try{ 
                parsed = JSON.parse(raw); 
            } catch { 
                console.error('error getting message',e?.body?.message);
            }

            this.openEmailComposer(parsed.Subject, parsed.Body);
        } catch (e) {
            // console.error(e);
        } finally {
            this.isLoading = false;
        }
    }

    get isShareBtnVisible() {
        return this.selectedCheckboxes.size === 0;
    }

    showToast(title, message, variant) {
        this.dispatchEvent(
            new ShowToastEvent({
                title: title,
                message: message,
                variant: variant,
            })
        );
    }

}