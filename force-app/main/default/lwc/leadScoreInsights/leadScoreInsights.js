import { LightningElement, api, wire } from 'lwc';
import getLeadScoreFromAgent from '@salesforce/apex/LeadScoreController.getLeadScoreFromAgent';
import getStoredLeadInsight from '@salesforce/apex/LeadScoreController.getStoredLeadInsight';
import canUserQualifyLead from '@salesforce/apex/LeadScoreController.canUserQualifyLead';
import qualifyLead from '@salesforce/apex/LeadScoreController.qualifyLead';
import getLeadScoreAveragesByConversionStatus from '@salesforce/apex/LeadScoreController.getLeadScoreAveragesByConversionStatus';
import getLastEmailOpenedStatus from '@salesforce/apex/LeadScoreController.getLastEmailOpenedStatus';
import getLeadEngagementCounts from '@salesforce/apex/LeadScoreController.getLeadEngagementCounts';
import getLeadScoreRules from '@salesforce/apex/LeadScoreController.getLeadScoreRules';
import { updateRecord } from 'lightning/uiRecordApi';
import ID_FIELD from '@salesforce/schema/Lead.Id';
import LEAD_SCORE_FIELD from '@salesforce/schema/Lead.Lead_Score__c';
import { getRecord } from 'lightning/uiRecordApi';
import STATUS_FIELD from '@salesforce/schema/Lead.Status';
import DATA_QUALITY_FIELD from '@salesforce/schema/Lead.Data_Quality_Score__c';
import { RefreshEvent } from 'lightning/refresh';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';

const FIELDS = [STATUS_FIELD];

const DATA_QUALITY = [DATA_QUALITY_FIELD];

export default class LeadScoreInsights extends LightningElement {
    scoreSummary = {};
    totalLeadScore = 0;
    positiveScore = 0;
    negativeScore = 0;
    webinarCount = 0;
    blogCount = 0;
    emailOpened;
    emailLinkClicked;

    averages;
    canQualify = false;

    showQualifyModal = false;
    qualifyModalTitle = '';
    qualifyModalMessage = '';
    scoringRules = {};
    avgScore;

    _recordId;
    @api
    set recordId(value) {
        this._recordId = value;
        let context = this;
        setTimeout(
            function () {
                context.fetchScore();
            },
            2000);
        this.initQualifyPrereqs();
    }
    get recordId() {
        return this._recordId;
    }
    leadScoreData;
    leadScoreData = { scoreBreakdown: [] };

    isLoading = true;
    isHandleRefreshInsightClick = false;
    hasFetchedFromAgent = false;
    error;
    leadStatus;
    isQualified = false;

    // connectedCallback() {
    //     this.fetchScore();
    // }

    initQualifyPrereqs() {
        canUserQualifyLead()
            .then(res => { this.canQualify = !!res; })
            .catch(() => { this.canQualify = false; });

        getLeadScoreAveragesByConversionStatus()
            .then(res => { this.averages = res; })
            .catch(() => { this.averages = null; });
    }

    @wire(getLeadScoreRules)
    wiredRules({ error, data }) {
        if (data) {
            this.scoringRules = data;
            console.log('Scoring rules:', this.scoringRules);
        } else if (error) {
            console.error('Error fetching score rules:', error);
        }
    }

    @wire(getRecord, { recordId: '$recordId', fields: FIELDS })
    wiredLead({ error, data }) {
        if (data) {
            this.leadStatus = data.fields.Status.value;
            this.isQualified = (this.leadStatus === 'Qualified');
        } else if (error) {
            this.isQualified = false;
        }
    }

    @wire(getRecord, { recordId: '$recordId', fields: DATA_QUALITY })
    wiredLead({ error, data }) {
        if (data) {
            const rawScore = data.fields.Data_Quality_Score__c.value || 0;
            this.dataQualityScore = this.calculateDataQualityScore(rawScore);
        } else if (error) {
            console.error('Error fetching Data Quality Score:', error);
            this.dataQualityScore = '0/20';
        }
    }

    @wire(getLeadEngagementCounts, { leadId: '$recordId' })
    wiredEngagement({ data, error }) {
        this.isLoading = false;
        if (data) {
            this.webinarCount = data.webinarAttendedCount ?? 0;
            this.blogCount = data.blogVisitedCount ?? 0;
            console.log('webinar Count->>', this.webinarCount);
            console.log('blog count->>>', this.blogCount);
        } else if (error) {
            console.error('Error fetching engagement data', error);
        }
    }

    dataScore;
    calculateDataQualityScore(rawScore) {
        const max = this.scoringRules['Data Quality'] || 20;
        this.dataScore = (rawScore * max) / 100;
        return `${this.dataScore}/${max}`;
        // const score = (rawScore * 20) / 100;
        // return `${score}/20`;
    }

    @wire(getLastEmailOpenedStatus, { leadId: '$recordId' })
    wiredStatus({ error, data }) {
        if (data !== undefined) {
            this.emailOpened = data.isOpened;
            this.emailLinkClicked = data.linkClicked;
            console.log('data--->', data);
        } else if (error) {
            console.error('Error fetching email status', error);
            this.isOpened = false;
        }
    }

    get emailOpenedScore() {
        const max = this.scoringRules['Email Open'] || 10;
        return this.emailOpened ? `${max}/${max}` : `0/${max}`;
        //return this.emailOpened ? '20/20' : '0/20';
    }

    get emailClicked(){
        const max = this.scoringRules['Email Clicked'] || 10;
        return this.emailLinkClicked ? `${max}/${max}` : `0/${max}`;
    }

    get qualifyButtonVariant() {
        if (!this.totalLeadScore || !this.averages) return 'neutral';
        const total = this.totalLeadScore;
        const nonConv = this.averages?.nonConvertedAvg ?? 0;
        const conv = this.averages?.convertedAvg ?? 0;
        if (total >= conv) return 'success';
        return 'destructive';
    }

    handleOpenQualifyModal() {
        if (!this.totalLeadScore || !this.averages) return;
        const total = this.totalLeadScore;
        const nonConv = this.averages?.nonConvertedAvg ?? 0;
        const conv = this.averages?.convertedAvg ?? 0;

        if (total <= nonConv) {
            this.qualifyModalTitle = 'Low Score Warning';
            this.qualifyModalMessage = "Lead doesn't have enough score, do you still want to mark it qualify?";
        } else if (total < conv) {
            this.qualifyModalTitle = 'Below Converted Average';
            this.qualifyModalMessage = "Lead doesn't have enough score, do you still want to mark it qualify?";
        } else {
            this.qualifyModalTitle = 'Confirm Qualification';
            this.qualifyModalMessage = 'Mark Lead as Qualified?';
        }
        this.showQualifyModal = true;
    }

    handleCloseQualifyModal() { this.showQualifyModal = false; }

    handleConfirmQualify() {
        this.showQualifyModal = false;
        qualifyLead({ leadId: this.recordId })
            .then(() => {
                this.dispatchEvent(new RefreshEvent());
            })
            .catch(err => {
                // console.error(err);
            });
    }

    fetchScore() {
        this.isLoading = true;
        console.log('lead recordId---', this.recordId);
        getStoredLeadInsight({ leadId: this.recordId })
            .then(result => {
                if(!result || result.trim() === '' || result === 'null' || result === null){
                    // this.showToast('Warning', 'There are no email conversations yet.', 'warning');
                    return;
                }
                this.formatData(result);
                this.error = null;
            })
            .catch(error => {
                this.error = error.body?.message || error.message;
                console.log('error---', this.error);
            })
            .finally(() => {
                this.isLoading = false;
            });
    }


    formatData(data) {
        const maxPositiveScore = this.scoringRules['Email Positive Reply'];
        const maxNegativeScore = this.scoringRules['Email Negative Reply'];

        let raw = data.replace(/```json/g, '')
            .replace(/```/g, '')
            .replace(/\u00A0/g, ' ')
            .replace(/[“”]/g, '"')
            .trim();
        try {
            const parsed = JSON.parse(raw);
            console.log(parsed.positive_score, parsed.negative_score);
            const normalizedPositive = (parsed.positive_score / 10) * maxPositiveScore;
            const normalizedNegative = -1 * (parsed.negative_score / 10) * maxNegativeScore;
            console.log('Normalized positive: ' + normalizedPositive);
            console.log('Normalized Negative: ' + normalizedNegative);
            const emailOpenScore = this.emailOpened ? 10 : 0;
            const linkClickScore = this.emailLinkClicked ? 10 : 0;
            console.log(Math.abs(parsed.negative_score), parsed.positive_score);
            console.log(Math.abs(parsed.negative_score) >= parsed.positive_score);
            if(Math.abs(parsed.negative_score) >= parsed.positive_score){
                this.negativeScore = normalizedNegative+'/'+maxNegativeScore;
                this.positiveScore = 0+'/'+maxPositiveScore;
                this.totalLeadScore = normalizedNegative + emailOpenScore + linkClickScore + this.dataScore + this.webinarCount + this.blogCount;
            } else{
                this.positiveScore = normalizedPositive+'/'+maxPositiveScore;
                this.negativeScore = 0+'/'+maxNegativeScore;
                this.totalLeadScore = normalizedPositive + emailOpenScore + linkClickScore + this.dataScore + this.webinarCount + this.blogCount;
            }
            //this.totalLeadScore = Math.max(0, Math.min(100, Math.round(this.totalLeadScore)));
            if(this.totalLeadScore > 100){
                this.totalLeadScore = 100;
            }
            this.updateLeadScoreField(this.totalLeadScore);
        } catch (error) {
            console.error('Error parsing leadScoreData:', error);
            this.error = 'Error formatting response data';
        }
    }

    getAvgScore(event){
        this.avgScore = event.detail;
    }

    get customCss(){
        return this.totalLeadScore > this.avgScore ? 'slds-theme_info' : 'slds-theme_error';
    }


    updateLeadScoreField(score) {
        const fields = {};
        fields[ID_FIELD.fieldApiName] = this.recordId;
        fields[LEAD_SCORE_FIELD.fieldApiName] = score;

        const recordInput = { fields };

        updateRecord(recordInput)
            .then(() => {
                console.log('Lead Updated successfully');
            })
            .catch(error => {
                console.log('Error updating lead:', error);
            });
    }


    // get totalScoreLabel() {
    //     if (this.leadScoreData) {
    //         return `${this.leadScoreData.totalScore} / ${this.leadScoreData.maxScore}`;
    //     }
    //     return '';
    // }


    getBadgeTheme(score) {
        if (score > 0) return 'slds-theme_success slds-m-left_x-small';
        if (score < 0) return 'slds-theme_error slds-m-left_x-small';
        return 'slds-theme_info slds-m-left_x-small';
    }

    // get gaugePercent() {
    //     if (this.totalLeadScore) {
    //         return (this.totalLeadScore / this.leadScoreData.maxScore) * 100;
    //     }
    //     return 0;
    // }

    get gaugeOffset() {
        const percent = this.gaugePercent;
        const totalLength = 125.6;
        return totalLength - (totalLength * percent) / 100;
    }

    get gaugeColor() {
        const percent = this.gaugePercent;
        if (percent >= 75) return "#2e844a"; // Green
        if (percent >= 40) return "#f4b400"; // Yellow
        return "#d93025"; // Red
    }

    handleOpenModal() {
        this.isHandleRefreshInsightClick = true;
    }

    handleRefreshInsight() {
        this.isLoading = true;
        this.isHandleRefreshInsightClick = false;
        getLeadScoreFromAgent({ leadId: this.recordId })
            .then(result => {
                if(!result || result.trim() === '' || result === 'null' || result === null){
                    this.showToast('Warning', 'There are no email conversations yet.', 'warning');
                    return;
                }
                this.formatData(result);
                this.error = null;
            })
            .catch(error => {
                this.error = error.body?.message || error.message;
            })
            .finally(() => {
                this.isLoading = false;
            });
    }

    handleClosedModal() {
        this.isHandleRefreshInsightClick = false;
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