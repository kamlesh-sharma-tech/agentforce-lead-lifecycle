import { LightningElement, api, track } from 'lwc';
import getDuplicateInsights from '@salesforce/apex/DuplicateInsightsController.getDuplicateInsights';
import mergeDuplicateLeads from '@salesforce/apex/DuplicateInsightsController.mergeDuplicateLeads';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';

export default class DuplicateLeadsTable extends LightningElement {
    
    @api recordId;
    _duplicateLeads;

    @track popupStyle = '';
    leadToMerge = null;
    isLoading = false;    
    showConfirmModal = false;
    showDuplicateLeadsButton = true;
    formattedDuplicateLeads;
    showformattedDuplicateLeads;
    showConfirmModalForMultipleLeads = false;
    @track selectedCheckboxes = new Set();  

    connectedCallback() {
        console.log('recordId----->',this.recordId);
    }

    @api
    set duplicateLeads( value ){
        this._duplicateLeads = value;
        this.formatData();
    }
    get duplicateLeads(){
        return this._duplicateLeads;
    }

    // Parse and format the raw duplicate leads JSON string into a usable array
    formatData() {
        try {
            let parsedObj = JSON.parse(this.duplicateLeads);
            let valueString = parsedObj.value;

            let match = valueString.match(/\[\s*{[\s\S]*?}\s*\]/);
            if (!match || !match[0]) {
                throw new Error('No valid JSON array found in "value"');
            }
            let jsonArray = JSON.parse(match[0]);
            this.formattedDuplicateLeads = jsonArray;
        } catch (error) {
            console.error('Error formatting data:', error.message);
            //this.formattedDuplicateLeads = '<b>Error formatting data</b>';
        }
    }


    handleShowDuplicateLeads(){
        this.showDuplicateLeadsButton = false;
        this.getDuplicateLeadsInsights();
    }

    //this function fetch the duplicate leads data based on recordid
    getDuplicateLeadsInsights(){

        this.isLoading = true;
        getDuplicateInsights({recordId: this.recordId })
        .then((result) => {
            this.duplicateLeads = result;
            this.isLoading = false;
            if (result.length === 0) {
                this.showformattedDuplicateLeads = false;
                this.formattedDuplicateLeads = false;
            } else {
                this.showformattedDuplicateLeads = true;
            }
        }).catch((err) => {
            this.isLoading = false;
        });

    }

    // Handle "Select All" checkbox and update all row checkboxes accordingly
    handleSelectAll(event){
        this.selectAll = event.target.checked;
        this.selectedCheckboxes.clear();
        this.template.querySelectorAll('lightning-input[data-id]').forEach(checkbox => {
            checkbox.checked = this.selectAll;
            console.log('checkbox.dataset.id: ',checkbox.dataset.id);
            if(this.selectAll){
                this.selectedCheckboxes.add(checkbox.dataset.id);
            }
        });
        this.selectedCheckboxes = new Set(this.selectedCheckboxes);
    }

    //handle individual checkbox change
    handleCheckboxChange(event){
        const leadId = event.target.dataset.id;
        if(event.target.checked){
            this.selectedCheckboxes.add(leadId);
        }else{
            this.selectedCheckboxes.delete(leadId);
        }
        this.selectedCheckboxes = new Set(this.selectedCheckboxes);
    }

    get handleMergeLeadsButtonVisiblity(){
        return this.selectedCheckboxes.size === 0;
    }

    //show confirmation modal for merging multiple selected leads
    handleMergeDuplicateLeads(event){

        this.showConfirmModalForMultipleLeads = true;
        const topOffset = 170;
        const leftOffset = 5;
        const rect = event.currentTarget.getBoundingClientRect();
        this.popupStyle = `position: fixed; top: ${rect.top - topOffset}px; left: ${rect.left - leftOffset}px;`;       
    }

    confirmMerge(){
        this.mergeDuplicateLead();
        this.showConfirmModalForMultipleLeads = false;
    }

    cancelMerge(){
        this.showConfirmModalForMultipleLeads = false;
    }


    //show confirmation modal for merging row selected lead
    handleAction(event) {

        const leadId = event.target.dataset.id;     
        this.leadToMerge = leadId;
        this.showConfirmModal = true;

        const topOffset = 170;
        const leftOffset = 5;
        const rect = event.currentTarget.getBoundingClientRect();
        console.log(rect.top, topOffset, rect.left, leftOffset);
        this.popupStyle = `position: fixed; top: ${rect.top - topOffset}px; left: ${rect.left - leftOffset}px;`;
    }

    // Confirm row-level merge and process it
    confirmRowLeadMerge(){

        this.selectedCheckboxes.add(this.leadToMerge);
        this.selectedCheckboxes = new Set(this.selectedCheckboxes);

        this.mergeDuplicateLead();

        this.selectedCheckboxes = new Set();
        this.showConfirmModal = false;
    }

    // Cancel row-level merge
    cancelRowLeadMerge(){
        this.showConfirmModal = false;
        this.leadToMerge = null;    
    }

    //this function handles the merge functionality of duplicate leads
    mergeDuplicateLead(){

        mergeDuplicateLeads({recordId: this.recordId , 
                             duplicateLeadIds: Array.from(this.selectedCheckboxes)})
        .then((result) => {
            this.showToast('Success', 'Lead Merge successfully', 'success'); 
            this.getDuplicateLeadsInsights();
        }).catch((err) => {
            this.showToast('Error', err.body?.message || 'An error occurred', 'error');
            this.getDuplicateLeadsInsights();
        });

    }

    //utility function for show the toast
    showToast(title, message, variant) {
        const evt = new ShowToastEvent({
            title,
            message,
            variant
        });
        this.dispatchEvent(evt);
    }
}