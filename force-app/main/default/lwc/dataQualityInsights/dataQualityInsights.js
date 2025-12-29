import { LightningElement, api, track, wire } from 'lwc';
import { updateRecord } from 'lightning/uiRecordApi';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { RefreshEvent } from "lightning/refresh";
import { NavigationMixin } from 'lightning/navigation';
import getDataQualityByField from '@salesforce/apex/DataQualityController.getDataQualityByField';
import findLead from '@salesforce/apex/DataQualityController.findLead';
import updateDataQualityInsight from '@salesforce/apex/DataQualityController.updateDataQualityInsight';
import getLeadInfo from '@salesforce/apex/DataQualityController.getLeadInfo';
import BROWSER_LOGO from '@salesforce/resourceUrl/browserLogo';
import USER_ID from '@salesforce/user/Id';
import { createRecord } from 'lightning/uiRecordApi';
import fetchDataQualityInsights from '@salesforce/apex/DataQualityController.fetchDataQualityInsights';
import createDataQualityInsight from '@salesforce/apex/DataQualityController.createDataQualityInsight';
import getLifecycleSettings from '@salesforce/apex/DataQualityController.getLifecycleSettings';
export default class DataQualityInsights extends NavigationMixin(LightningElement) {
    browserLogo = BROWSER_LOGO;
    userId = USER_ID;
    @track formattedData = '';
    @api recordId;
    @api totalPoints = 0;
    maxPossiblePoints = 0;
    @track selectedRows = new Set();
    @track isApplyDisabled = true;
    showInsightsButton = true;
    callTheFlow = false;
    @track selectedField = null;
    @track selectedValue = null;
    @track popupStyle = '';
    @track selectAll = false;
    @track selectedCheckboxes = new Set();
    @track showConfirmationPopup = false;
    @track goodDataList = [];
    @track poorDataList = [];
    @track showFeedbackModal = false;
    @track selectedFieldName = '';
    @track removeSuggestion = false;
    @track showWebsiteBtn = false;
    @track isLoading = false; // Add loading state
    @track _recordData; // Store the internal record data
    @track declineReasonValue;
    @track showDeclinePopup;
    @track feedbackDeclined;
    @track feedbackAccepted;
    @track disqualificationInsight;
    showDisqualifyPrompt;
    buttonLabel = 'Disqualify Lead';
    disableButton;
    dataQualityScore;
    disButtonStyle;
    askForFeedback;
    showDeclineModal;
    anchorEl;
    boundReposition;
    oldValue;
    feedbackRecordId;
    feedbackRequired;
    showUpdatePopup;
    isInternalAgent;
    lifeCycleSetting;

    // Fixed recordData setter/getter
    @api
    set recordData(value) {
        console.log('recordData setter called with:', value);

        if (value && value !== this._recordData) {
            this._recordData = value;

            // Process the data immediately when received
            this.formatData(value);
        }
    }

    get recordData() {
        return this._recordData;
    }

    connectedCallback() {
        console.log('connectedCallback - recordId:', this.recordId);
        this.boundReposition = this.updatePopupPosition.bind(this);
        window.addEventListener('scroll', this.boundReposition, true);
        window.addEventListener('resize', this.boundReposition);
        //this.getLeadInfo();
        this.getLifecycleSettings();
        // Only fetch data if we don't have recordData and we have a recordId
        // if (!this._recordData && this.recordId) {
        // }

        //this.fetchDataQualityInsights(true);
    }

    disconnectedCallback() {
        window.removeEventListener('scroll', this.boundReposition, true);
        window.removeEventListener('resize', this.boundReposition);
    }

    getLifecycleSettings() {
        getLifecycleSettings({})
            .then(result => {
                this.lifeCycleSetting = result.Data_Quality_Insights_Source__c;
                if (this.lifeCycleSetting === 'Salesforce AI') {
                    this.isInternalAgent = true;
                }
                this.fetchLeadData();
                console.log('this.lifeCycleSetting===', this.lifeCycleSetting);
            })
    }
    createDataQualityInsight() {
        const combinedList = [...this.goodDataList, ...this.poorDataList];
        const fullJSON = {
            type: "Text",
            value: `Here is the data quality evaluation for the Lead record:\n\n${JSON.stringify(combinedList, null, 2)}`
        };

        const jsonString = JSON.stringify(fullJSON);
        createDataQualityInsight({ leadId: this.recordId, insightJson: jsonString, setting: this.lifeCycleSetting })
            .then(result => {
                console.log('Insight Record Created');
                this.showInsightsButton = false;
            })
    }
    fetchDataQualityInsights() {
        this.isLoading = true;
        fetchDataQualityInsights({ leadId: this.recordId })
            .then(result => {
                if (result === 'Call Agent' && this.lifeCycleSetting === 'Salesforce AI') {
                    this.fetchLeadData();
                    return;
                }
                let cleanJson = result.replace(/^json\s*/i, '').trim();
                cleanJson = cleanJson.replace(/```/g, '').trim();

                // Step 2: now parse
                let parsedResult = JSON.parse(cleanJson);
                console.log('parsedResult', parsedResult);
                try {
                    this.showInsightsButton = false;
                    this.isLoading = false;
                    //parsedResult = JSON.parse(inner);
                    for (const [field, details] of Object.entries(parsedResult)) {
                        if ((details.Rating || "").trim().toLowerCase() === "good") {
                            this.goodDataList.push({ fieldname: field, ...details });
                        } else if ((details.Rating || "").trim().toLowerCase() === "poor") {
                            this.poorDataList.push({ fieldname: field, ...details });
                        }
                    }
                    this.formattedData = Object.entries(parsedResult).map(([field, details]) => {
                        let fieldValue = this.record ? this.record[field] : '';
                        return {
                            fieldname: field,
                            ...details,
                            fieldValue: fieldValue !== undefined ? fieldValue : ''
                        };
                    });
                    this.createDataQualityInsight();
                    this.calculateTotalPoints();

                    // this.formattedData = parsedResult.map(row => {
                    //     let fieldValue = this.record ? this.record[row.fieldname] : '';
                    //     return {
                    //         ...row,
                    //         fieldValue: fieldValue !== undefined ? fieldValue : ''
                    //     };
                    // });
                } catch (e) {
                    this.isLoading = false;
                    this.showInsightsButton = false;
                    console.error('Failed to parse:', e.body || e.body?.message);
                }

            })
            .catch(error => {
                this.isLoading = false;
                this.showInsightsButton = false;
                this.showToast('Error fetching insight:', error?.Message || error?.body?.message, 'error');
                console.log('Error fetching insight:', error);
            });
    }

    // Separate method for fetching lead data
    fetchLeadData() {
        console.log('Fetching lead data...', this.lifeCycleSetting);
        this.isLoading = true;
        this.getLeadInsight();
    }

    getLeadInsight(){
        findLead({ leadId: this.recordId })
            .then(result => {
                if (result) {
                    this.isLoading = false;
                    this.formatData(result);
                    this.showInsightsButton = false;
                } else {
                    this.isLoading = false;
                    console.warn('No data returned from findLead');
                    this.resetToInitialState();
                }
            })
            .catch(error => {
                this.isLoading = false;
                console.error('Error in fetchLeadData:', error);
                this.showToast('Error', 'Failed to load data quality insights', 'error');
                this.resetToInitialState();
            })
    }

    formatData(recordData) {
        this.showInsightsButton = false;
        try {
            // Handle null or undefined data
            if (!recordData) {
                console.warn('formatData: recordData is null or undefined');
                this.formattedData = [];
                return;
            }

            let parsedObj;

            // Handle different data formats
            if (typeof recordData === 'string') {
                parsedObj = JSON.parse(recordData);
            } else if (typeof recordData === 'object') {
                parsedObj = recordData;
            } else {
                throw new Error('Invalid recordData format');
            }

            let valueString = parsedObj.value;
            if (!valueString) {
                console.warn('formatData: No value property found');
                this.formattedData = [];
                return;
            }

            // Extract JSON array from the value string
            let match = valueString.match(/\[\s*{[\s\S]*?}\s*\]/);
            if (!match || !match[0]) {
                console.warn('formatData: No valid JSON array found in value');
                this.formattedData = [];
                return;
            }

            let jsonArray = JSON.parse(match[0]);

            jsonArray = jsonArray.map(row => {
                if (row.fieldname === "Website" && row.suggestValue === "URL_Redacted") {
                    return {
                        ...row,
                        suggestValue: null
                    };
                }
                return row;
            });

            // Process the data
            // this.formattedData = jsonArray;
            console.log('jsonArray->>>', JSON.stringify(jsonArray));

            this.formattedData = jsonArray.map(row => {
                let fieldValue = this.record ? this.record[row.fieldname] : '';
                return {
                    ...row,
                    fieldValue: fieldValue !== undefined ? fieldValue : ''
                };
            });

            console.log('formattedData->>>>', JSON.stringify(this.formattedData));

            // const poorRatings = ['Poor', 'Bad', 'Needs Improvement', 'Needs Attention'];
            // const poorFields = new Set(
            //     jsonArray
            //         .filter(row => poorRatings.includes(row.Rating))
            //         .map(row => row.FieldName) // change to any field you want to track
            // );

            // Filter data into good and poor lists
            this.poorDataList = jsonArray.filter(row =>
                row.Rating === 'Poor' || row.Rating === 'Bad'
            );

            this.goodDataList = jsonArray.filter(row =>
                row.Rating === 'Fair' || row.Rating === 'Good'
            );

            // Update UI state
            this.showInsightsButton = false;
            this.maxPossiblePoints = this.formattedData.length * 4;
            this.showInsightsButton = false;
            this.createDataQualityInsight();
            this.calculateTotalPoints();


        } catch (error) {
            console.error('Error in formatData:', error);
            this.formattedData = [];
            this.poorDataList = [];
            this.goodDataList = [];
            this.showToast('Error', 'Failed to format data quality insights', 'error');
        }
    }

    handleShowInsights() {
        console.log('handleShowInsights called');
        this.showInsightsButton = false;
        if (!this.isInternalAgent) {
            this.isLoading = true;
            this.fetchDataQualityInsights();
        } else {
            this.callTheFlow = true;
        }
    }

    handleRecalculateInsights() {
        console.log('Recalculating insights');
        this.formattedData = '';
        this.poorDataList = [];
        this.goodDataList = [];
        if (!this.isInternalAgent) {
            this.isLoading = true;
            this.fetchDataQualityInsights();
        } else {
            this.callTheFlow = true;
        }
        this.calculateTotalPoints();
    }

    // Reset component to initial state
    resetToInitialState() {
        this.formattedData = '';
        this.poorDataList = [];
        this.goodDataList = [];
        this.showInsightsButton = true;
        this.callTheFlow = false;
        this.totalPoints = 0;
        this.maxPossiblePoints = 0;
    }

    getLeadInfo() {
        getLeadInfo({ leadId: this.recordId })
            .then(result => {
                if (result?.Status === 'Unqualified') {
                    this.buttonLabel = 'Disqualified';
                    this.disableButton = true;
                }
                this.dataQualityScore = result?.Data_Quality_Score__c;
                this.disButtonStyle = this.dataQualityScore <= 30 ? 'color : White; background-color: Red' : '';
            })
            .catch(error => {
                console.log('Error fetching disqualification insight:', error);
                this.showToast('Error', error.getMessage || error.message, 'error');
            });
    }

    get percentage() {
        return this.maxPossiblePoints ? Math.round((this.totalPoints / this.maxPossiblePoints) * 100) : 0;
    }

    calculateTotalPoints() {
        if (!this.formattedData || this.formattedData.length === 0) {
            this.totalPoints = 0;
            this.maxPossiblePoints = 0;
            return;
        }

        // Count only rows that have a Rating (regardless of fieldValue)
        let validRows = 0;

        this.totalPoints = this.formattedData.reduce((sum, row) => {
            // Only check for Rating existence, not fieldValue
            if (!row.Rating) return sum;

            validRows++; // Count this as a valid row for scoring

            const rating = row.Rating.toLowerCase();
            if (rating === 'poor' || rating === 'bad') {
                return sum + 2;
            }
            if (rating === 'fair') {
                return sum + 3;
            }
            if (rating === 'good') {
                return sum + 4;
            }
            return sum;
        }, 0);

        // Update maxPossiblePoints based on actual valid rows
        this.maxPossiblePoints = validRows * 4;

        console.log('Score calculation:', {
            totalPoints: this.totalPoints,
            maxPossiblePoints: this.maxPossiblePoints,
            percentage: this.percentage,
            validRows: validRows,
            totalRows: this.formattedData.length
        });

        this.updateDataQualityScoreField();
    }

    get inputVariables() {
        return [
            {
                name: 'recordId',
                type: 'String',
                value: this.recordId
            },
        ];
    }

    get gaugeOffset() {
        const maxDashArray = 125.6;
        return maxDashArray - (this.percentage / 100) * maxDashArray;
    }

    get gaugeColor() {
        if (this.percentage <= 20) return '#E74C3C';
        if (this.percentage <= 40) return '#F39C12';
        if (this.percentage <= 60) return '#F1C40F';
        if (this.percentage <= 80) return '#2ECC71';
        return '#27AE60';
    }

    get emojiFace() {
        if (this.percentage <= 20) return '😡';
        if (this.percentage <= 40) return '😕';
        if (this.percentage <= 60) return '😐';
        if (this.percentage <= 80) return '🙂';
        return '😁';
    }

    get emojiTooltip() {
        if (this.percentage <= 20) return 'Very Poor';
        if (this.percentage <= 40) return 'Poor';
        if (this.percentage <= 60) return 'Average';
        if (this.percentage <= 80) return 'Good';
        return 'Excellent';
    }

    get hasPoorData() {
        return this.poorDataList && this.poorDataList.length > 0;
    }

    get hasGoodData() {
        return this.goodDataList && this.goodDataList.length > 0;
    }

    handleFixTypo(event) {
        this.showUpdatePopup = true;
        this.selectedField = event.currentTarget.dataset.field;
        this.selectedValue = event.currentTarget.dataset.value;
        const match = this.poorDataList.find(
            row => row.fieldname === this.selectedField
        );
        this.oldValue = match ? match.fieldValue : null;
        this.anchorEl = event.currentTarget; // <— important
        this.updateWebsiteBtnState();
        this.updatePopupPosition();

        // const topOffset = 130;
        // const leftOffset = 5;
        // const rect = event.currentTarget.getBoundingClientRect();
        // this.popupStyle = `position: fixed;top: ${rect.top - topOffset}px; left: ${rect.left - leftOffset}px;`;

        // if (this.selectedField === 'Website' && this.selectedValue) {
        //     this.showWebsiteBtn = true;
        //     this.recordUrl = this.selectedValue;
        // } else {
        //     this.showWebsiteBtn = false;
        //     this.recordUrl = null;
        // }
    }

    updateWebsiteBtnState() {
        if (this.selectedField === 'Website' && this.selectedValue) {
            this.showWebsiteBtn = true;
            this.recordUrl = this.selectedValue;
        } else {
            this.showWebsiteBtn = false;
            this.recordUrl = null;
        }
    }

    updatePopupPosition() {
        if (!this.anchorEl) return;

        const topOffset = 130;
        const leftOffset = 5;

        const rect = this.anchorEl.getBoundingClientRect();

        const top = Math.max(8, rect.top - topOffset);
        const left = Math.max(8, rect.left - leftOffset);

        this.popupStyle = `position: fixed; top: ${top}px; left: ${left}px;`;
    }

    closePopup() {
        this.selectedValue = null;
        this.anchorEl = null;
        this.popupStyle = '';
    }

    confirmUpdate(event) {
        this.getDataQuality(false);
        // const topOffset = 170;
        // const leftOffset = 5;
        // const rect = event.currentTarget.getBoundingClientRect();
        // this.popupStyle = `position: fixed; top: ${rect.top - topOffset}px; left: ${rect.left - leftOffset}px;`;
        this.askForFeedback = true;
        this.feedbackAccepted = true;
        // this.anchorEl = event.currentTarget;
        this.updatePopupPosition();
        if (!this.selectedValue || !this.selectedField) {
            console.warn('No selected value or field for update');
            return;
        }

        const fields = {};
        fields['Id'] = this.recordId;
        fields[this.selectedField] = this.selectedValue;

        const recordInput = { fields };

        updateRecord(recordInput)
            .then(() => {
                this.updateFieldValue({ [this.selectedField]: this.selectedValue });
                //this.popupStyle = '';
                this.showWebsiteBtn = false;
                this.showToast('Success', `${this.selectedField} updated successfully!`, 'success');
                const fields = {
                    Old_Value__c: this.oldValue,
                    Accepted_Value__c: this.selectedValue,
                    Lead__c: this.recordId,
                    Data_Quality__c: this.selectedFieldName,
                    Logged_User__c: this.userId
                };

                const recordInput = {
                    apiName: 'Agent_Feedback__c',
                    fields
                };

                createRecord(recordInput)
                    .then(record => {
                        this.feedbackRecordId = record.id;
                        this.selectedValue = null;
                        this.showUpdatePopup = false;
                        console.log('Created record Id: ', record.id);
                    })
                    .catch(error => {
                        console.error('Error creating record: ', error);
                    });
                this.dispatchEvent(new RefreshEvent());
            })
            .catch(error => {
                console.error('Error updating record:', error);
                this.showToast('Error', 'Failed to update record', 'error');
            });
    }

    updateFieldValue(updatesMap) {
        const updatedPoorList = [];
        let updatedGoodList = [...this.goodDataList];

        this.poorDataList.forEach(row => {
            if (updatesMap[row.fieldname]) {
                const updatedRow = {
                    ...row,
                    fieldValue: updatesMap[row.fieldname],
                    OutputMessage: 'Valid',
                    suggestValue: null,
                    Rating: 'Good'
                };
                updatedGoodList.push(updatedRow);
            } else {
                updatedPoorList.push(row);
            }
        });

        this.poorDataList = updatedPoorList;
        this.goodDataList = updatedGoodList;
        this.formattedData = [...updatedGoodList, ...updatedPoorList];

        this.updateLeadAgentInsight();
        this.calculateTotalPoints();
    }

    cancelUpdate() {
        this.feedbackDeclined = true;
        this.showUpdatePopup = false;
        //this.selectedValue = null;
        this.showWebsiteBtn = false;
        this.getDataQuality(true);
    }

    getDataQuality(showModal) {
        console.log('showModal===', showModal);
        getDataQualityByField({ fieldName: this.selectedField })
            .then(result => {
                if (result) {
                    this.selectedFieldName = result.Id;
                    if (showModal) {
                        this.showFeedbackModal = true;
                    }
                } else {
                    this.showToast('Error', 'No Data Quality record found for this field', 'error');
                }
            })
            .catch(error => {
                console.error('Error fetching data quality by field:', error);
                this.showToast('Error', 'Failed to fetch Data Quality record', 'error');
            });
    }

    showToast(title, message, variant) {
        const evt = new ShowToastEvent({
            title,
            message,
            variant
        });
        this.dispatchEvent(evt);
    }

    handleSelectAll(event) {
        this.selectAll = event.target.checked;
        this.selectedCheckboxes.clear();

        this.template.querySelectorAll('lightning-input[data-field]').forEach(checkbox => {
            checkbox.checked = this.selectAll;
            if (this.selectAll) {
                this.selectedCheckboxes.add(checkbox.dataset.field);
            }
        });

        this.selectedCheckboxes = new Set(this.selectedCheckboxes);
    }

    handleCheckboxChange(event) {
        const field = event.target.dataset.field;
        if (event.target.checked) {
            this.selectedCheckboxes.add(field);
        } else {
            this.selectedCheckboxes.delete(field);
        }
        this.selectedCheckboxes = new Set(this.selectedCheckboxes);
    }

    get handleButtonVisiblity() {
        return this.selectedCheckboxes.size === 0;
    }

    handleApplyInsights(event) {
        this.showConfirmationPopup = true;

        const topOffset = 170;
        const leftOffset = 5;
        const rect = event.currentTarget.getBoundingClientRect();
        this.popupStyle = `position: fixed; top: ${rect.top - topOffset}px; left: ${rect.left - leftOffset}px;`;
    }

    handleManageFeedback() {
        console.log('Navigating to Agent Feedback list view');
        this[NavigationMixin.Navigate]({
            type: 'standard__objectPage',
            attributes: {
                objectApiName: 'Agent_Feedback__c',
                actionName: 'list'
            },
            state: {
                filterName: 'All'
            },
        });
    }

    confirmApplyInsights() {
        let fields = { Id: this.recordId };
        let updatesMap = {};

        this.selectedCheckboxes.forEach(fieldName => {
            let row = this.formattedData.find(row => row.fieldname === fieldName);
            if (row && row.suggestValue) {
                fields[fieldName] = row.suggestValue;
                updatesMap[fieldName] = row.suggestValue;
            }
        });

        updateRecord({ fields })
            .then(() => {
                this.showToast('Success', 'Selected insights applied successfully!', 'success');
                this.updateFieldValue(updatesMap);
                this.clearSelections();
            })
            .catch(error => {
                console.error('Error updating record:', error);
                this.showToast('Error', 'Failed to apply insights', 'error');
            });

        this.showConfirmationPopup = false;
    }

    updateLeadAgentInsight() {
        console.log('Updating Lead Agent Insight');

        const combinedList = [...this.goodDataList, ...this.poorDataList];
        const fullJSON = {
            type: "Text",
            value: `Here are the data quality ratings and suggestions for the Lead record:\n\n${JSON.stringify(combinedList, null, 2)}`
        };

        const jsonString = JSON.stringify(fullJSON);

        updateDataQualityInsight({
            leadId: this.recordId,
            insightJson: jsonString,
            setting: this.lifeCycleSetting
        })
            .then(() => {
                console.log('Insight updated successfully');
            })
            .catch(error => {
                console.error('Error updating insight:', error);
                this.showToast('Error', 'Failed to update Lead Agent Insight', 'error');
            });
    }

    updateDataQualityScoreField() {
        if (!this.recordId) return;

        const fields = {
            Id: this.recordId,
            Data_Quality_Score__c: this.percentage
        };

        const recordInput = { fields };
        updateRecord(recordInput)
            .then(() => {
                console.log('Data_Quality_Score__c updated successfully to:', this.percentage);
                this.getLeadInfo();
            })
            .catch(error => {
                console.error('Error updating Data_Quality_Score__c:', error);
                // Don't show toast for this internal update
            });
    }

    cancelApplyInsights() {
        this.showConfirmationPopup = false;
    }

    clearSelections() {
        this.selectedCheckboxes = new Set();
        this.selectAll = false;
        this.template.querySelectorAll('lightning-input[data-field]').forEach(checkbox => {
            checkbox.checked = false;
        });
    }

    handleFeedbackClick(event) {
        this.selectedField = event.target.dataset.field;
        const match = this.poorDataList.find(
            row => row.fieldname === this.selectedField
        );
        this.oldValue = match ? match.fieldValue : null;
        this.getDataQuality(true);
        // getDataQualityByField({ fieldName: this.selectedField })
        //     .then(result => {
        //         if (result) {
        //             this.selectedFieldName = result.Id;
        //             this.showFeedbackModal = true;
        //         } else {
        //             this.showToast('Error', 'No Data Quality record found for this field', 'error');
        //         }
        //     })
        //     .catch(error => {
        //         console.error('Error fetching data quality by field:', error);
        //         this.showToast('Error', 'Failed to fetch Data Quality record', 'error');
        //     });
    }

    handleCloseFeedback() {
        this.selectedValue = null;
        this.showFeedbackModal = false;
    }

    handleSuggestionChange(event) {
        this.removeSuggestion = event.target.checked;
    }

    handleFeedbackSubmit(event) {
        event.preventDefault();
        const fields = event.detail.fields;
        if (this.feedbackDeclined === true) {
            fields.Action_Type__c = 'Declined';
        }
        if (this.feedbackAccepted === true) {
            fields.Action_Type__c = 'Accepted';
        }
        if (this.feedbackRequired === true && fields.Feedback_Description__c === '') {
            this.showToast('Error', 'Feedback Description is required', 'error');
            return;
        }
        this.template.querySelector('lightning-record-edit-form').submit(fields);
    }

    handleFeedbackSuccess() {
        this.showToast('Success', 'Thank you for your feedback. It will help us improve future suggestions.', 'success');

        if (this.removeSuggestion && this.selectedField) {
            this.poorDataList = this.removeSuggestedValue(this.poorDataList, this.selectedField);
        }

        this.showFeedbackModal = false;
        this.selectedFieldName = '';
        this.removeSuggestion = false;
        this.selectedValue = null;

        this.updateLeadAgentInsight();
    }

    removeSuggestedValue(arr, fieldName) {
        return arr.map(obj =>
            obj.fieldname === fieldName ? { ...obj, suggestValue: null } : obj
        );
    }

    handleFlowStatusChange(event) {
        console.log('Flow status changed:', event.detail.status);

        if (event.detail.status === 'FINISHED') {
            // Add longer delay and better error handling
            setTimeout(() => {
                console.log('Flow finished, fetching updated data');
                this.fetchLeadData();
                this.callTheFlow = false;
            }, 1000); // Increased delay to 1000ms
        } else if (event.detail.status === 'ERROR') {
            console.error('Flow error:', event.detail);
            this.callTheFlow = false;
            this.showToast('Error', 'Failed to run data quality flow', 'error');
        }
    }

    handleWebsite() {
        if (this.recordUrl) {
            window.open(this.recordUrl, '_blank');
        }
    }

    handleDisqualifyLead(event) {
        this.disqualificationInsight = this.poorDataList.map(item => item.OutputMessage).join(', ');
        this.showDeclineModal = true;
    }

    confirmFeedback() {
        this.showFeedbackModal = true;
        this.askForFeedback = false;
        this.feedbackRequired = true;
        this.getDataQuality(true);
        this.anchorEl = null;
        this.popupStyle = '';
    }

    cancelFeedback() {
        this.askForFeedback = false;
        this.anchorEl = null;
        this.popupStyle = '';
    }

    handleDeclineReason(event) {
        console.log('insight', event.detail.value);
        this.disqualificationInsight = event.detail.value;
    }

    handleClose() {
        this.showDeclineModal = false;
    }

    handleSubmit() {
        if (this.disqualificationInsight === '' || this.disqualificationInsight === null || this.disqualificationInsight === undefined) {
            this.showToast('Error', 'Please provide a reason for disqualification', 'error');
            return;
        }
        const fields = {
            Id: this.recordId,
            Status: 'Unqualified',
            Disqualify_Reason__c: this.disqualificationInsight
        };

        updateRecord({ fields })
            .then(() => {
                this.showToast('Lead Disqualified', 'Lead status updated to Unqualified.', 'success');
                this.disqualificationInsight = null;
                this.showDeclineModal = false;
                this.buttonLabel = 'Disqualified';
                this.disableButton = true;
                //this.formattedData = '';
            })
            .catch(error => {
                this.showToast('Error', error.message || error.body.message, 'error');
                this.showDeclineModal = false;
            });
    }
}