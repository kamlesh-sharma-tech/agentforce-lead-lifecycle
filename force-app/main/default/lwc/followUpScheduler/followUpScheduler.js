import { LightningElement, api, wire, track } from 'lwc';
import { CurrentPageReference } from 'lightning/navigation';
import sendAvailabilityEmail from '@salesforce/apex/TaskController.sendAvailabilityEmail';
import scheduleMeeting from '@salesforce/apex/GoogleCalendarService.scheduleMeeting';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { CloseActionScreenEvent } from 'lightning/actions';
import { getRecord, getFieldValue } from "lightning/uiRecordApi";
import EMAIL from "@salesforce/schema/Lead.Email";
import { NavigationMixin } from 'lightning/navigation';
import { encodeDefaultFieldValues } from 'lightning/pageReferenceUtils';
const FIELDS = [EMAIL];

export default class FollowUpScheduler extends NavigationMixin(LightningElement) {
    @api activeTab;
    @api recordId;
    callTheFlow = true;
    @track slots;
    showSlots;
    showMeeting;
    notEligibleMessage;
    taskRecordId;
    @track dateTimeVal;
    subjectOptions;
    taskRec = {
        subject: '',
        followUpTime: '',
        recordId: ''
    }
    selectedSubject;
    showTask = true;
    meetingSlot;
    @track formattedMeetingSlot;
    formattedMeetingDate;
    emailsList = [];
    selectedEmail;
    additionalEmails;
    selectedDuration = 30;
    @track selectedAvailability = [];
    activityDates = [];

    @wire(CurrentPageReference)
    getStateParameters(currentPageReference) {
        if (currentPageReference && !this.recordId) {
            this.recordId = currentPageReference.state.recordId;
        }
    }

    @wire(getRecord, { recordId: "$recordId", fields: FIELDS })
    lead;

    get leadEmail() {
        return getFieldValue(this.lead.data, EMAIL);
    }

    connectedCallback() {
        console.log('recordId--->', this.recordId);
    }
    get inputVariables() {
        return [
            {
                name: 'recordId',
                type: 'String',
                value: this.recordId
            }
        ];
    }

    handleTabChange(event) {
        this.activeTab = event.target.label;
        console.log('Switched to tab:', this.activeTab);
        if (this.activeTab === 'Schedule Meeting') {
            this.showMeeting = true;
            this.showTask = false;
        } else {
            this.showTask = true;
        }
    }


    handleTabChangeEvent(event) {
        this.meetingSlot = false;

    }

    handleAvailabilitySelected(event) {
        const slot = {
            date: event.detail.date,
            time: event.detail.time
        };

        // check if already selected
        const index = this.selectedAvailability.findIndex(
            s => s.date === slot.date && s.time === slot.time
        );

        if (index > -1) {
            this.selectedAvailability = this.selectedAvailability.filter(
                (s, i) => i !== index
            );
        } else {
            this.selectedAvailability = [...this.selectedAvailability, slot];
        }

        this.selectedAvailability = [...this.selectedAvailability].sort((a, b) => {
            const dateA = new Date(`${a.date} ${a.time}`);
            const dateB = new Date(`${b.date} ${b.time}`);
            return dateA - dateB;
        });

        console.log('selectedAvailability--->', JSON.stringify(this.selectedAvailability));
    }

    handleFlowStatusChange(event) {
        const status = event.detail.status;
        if (status === 'FINISHED' || status === 'FINISHED_SCREEN') {
            const outputs = event.detail.outputVariables;
            const jsonVar = outputs.find(v => v.name === 'varActivityJson');
            const actDates = outputs.find(v => v.name === 'varActivityDates');
            this.activityDates = actDates.value;
            console.log('activityDates--->', this.activityDates.length);
            this.showSlots = true;
            const vat = JSON.parse(jsonVar.value);
            console.log('jsonVar--->', vat.schedules.length);
            if (vat.schedules.length === 0 || this.activityDates.length <= 2) {
                this.notEligibleMessage = 'This customer is not eligible for the service.';
                this.callTheFlow = false;
            } else {
                this.notEligibleMessage = '';
                this.slots = jsonVar.value;
                this.callTheFlow = false;
            }
        }
    }

    handleTaskCreation(event){
        this.dispatchEvent(new CloseActionScreenEvent());
        this.showToast('Success', 'Task Created Successfully', 'success');
    }

    handleSlotSelected() {

    }

    handleSendAvailabilityEmail() {
        sendAvailabilityEmail({
            recordId: this.recordId,
            slotsJson: JSON.stringify(this.selectedAvailability)
        })
            .then(result => {
                var pageRef = {
                    type: "standard__quickAction",
                    attributes: {
                        apiName: "Lead.Send_Email"
                    },
                    state: {
                        recordId: this.recordId,
                        defaultFieldValues:
                        encodeDefaultFieldValues({
                        HtmlBody: result.htmlBody,
                        Subject : result.subject,
                    })
                    }
                };

                this[NavigationMixin.Navigate](pageRef);
            })
            .catch(error => {
                console.error('Error scheduling meeting', error);
            });

    }

    handleMeetingSlotSelected(event) {
        console.log('Event---', event.detail.date);
        if (event.detail.date && event.detail.time) {
            this.meetingSlot = true;
            this.formattedMeetingDate = event.detail.date;
            this.formattedMeetingSlot = event.detail.time;
            console.log('dateTimeVal', this.formattedMeetingSlot);
        }
    }

    handleEmailChange(event) {
        this.selectedEmail = event.detail.value;
        this.additionalEmails = this.selectedEmail
            .split(',')
            .map(email => email.trim())
            .filter(email => email.length > 0);
    }

    handleDurationChange(event) {
        this.selectedDuration = event.detail.value;
    }

    handleSendInvite(event) {
        this.emailsList = [];

        if (this.leadEmail) {
            this.emailsList.push(this.leadEmail);
        }

        this.additionalEmails?.forEach(email => {
            if (!this.emailsList.includes(email)) {
                this.emailsList.push(email);
            }
        });
        console.log('Emails --->', JSON.stringify(this.emailsList));
        const jsDate = new Date(`${this.formattedMeetingDate} ${this.formattedMeetingSlot}`);
        const apexDatetime = jsDate.toISOString();

        scheduleMeeting({
            attendeeEmails: this.emailsList,
            startTime: apexDatetime,
            durationMinutes: this.selectedDuration,
            title: 'Follow-Up Scheduling Meeting',
            description: 'Follow-up scheduling meeting for the lead.'
        })
            .then(result => {
                this.dispatchEvent(new CloseActionScreenEvent());
                this.showToast('Success', 'Meeting Scheduled Successfully', 'success');
            })
            .catch(error => {
                console.error('Error scheduling meeting', error);
            });
    }

    handleCancel(){
        this.dispatchEvent(new CloseActionScreenEvent());
        this.dispatchEvent(new CustomEvent('closescreen', {
            detail: {}
        }));
    }

    showToast(title, message, variant) {
        const evt = new ShowToastEvent({
            title,
            message,
            variant
        });
        this.dispatchEvent(evt);
    }

}