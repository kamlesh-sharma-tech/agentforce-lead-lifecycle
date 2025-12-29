import { LightningElement, api } from 'lwc';
export default class LeadLifecycleInsights extends LightningElement {
    @api recordData;
    @api recordId;
}