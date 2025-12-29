import { LightningElement, api, track, wire } from 'lwc';
import getLeadSkillScores from '@salesforce/apex/LeadSkillScoringController.getLeadSkillScores';
import fetchLeadSkillScores from '@salesforce/apex/LeadSkillScoringController.fetchLeadSkillScores';
import getActiveServiceResources from '@salesforce/apex/LeadSkillScoringController.getAllActiveServiceResources';
import routeLeadToAgent from '@salesforce/apex/LeadSkillScoringController.routeLeadToAgent';
import routeThroughOmni from '@salesforce/apex/LeadSkillScoringController.routeThroughOmni';
import getMatchingServiceResources from '@salesforce/apex/LeadSkillScoringController.getMatchingServiceResources';
import { getRecord, getFieldValue } from "lightning/uiRecordApi";
import { subscribe, unsubscribe, onError } from 'lightning/empApi';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import INDUSTRY from "@salesforce/schema/Lead.Required_Industry__c";
const FIELDS = [INDUSTRY];
export default class LeadWeightageRouting extends LightningElement {

    channelName = '/event/Lead_Update_Event__e';
    subscription = {};
    @api recordId;
    @track isModalOpen = false;
    @track isConfirmModal = false;
    @track isLoading = false;
    @track isLoadingUsers = false;
    @track error;
    @track userError;

    @track industryScore = 0;
    @track roleScore = 0;
    @track regionScore = 0;

    @track serviceResources = [];
    @track availableUsers = [];
    @track filteredUsers = [];
    @track selectedUser = null;
    @track searchTerm = '';
    @track showAllUsers = false;
    @track generateSkillScore;
    jsonRec = {
        "industryName": '',
        "industryScore": 0,
        "roleScore": 0,
        "regionScore": 0
    }
    showSpinner;;

    skills;

    @wire(getRecord, { recordId: "$recordId", fields: FIELDS })
    lead;

    get leadIndustry() {
        const value = getFieldValue(this.lead.data, INDUSTRY);
        return value ? value : 'Unknown';
    }

    get availableUsersCount() {
        return this.availableUsers.length;
    }

    get hasFilteredUsers() {
        return this.filteredUsers.length > 0;
    }

    get isAssignButtonDisabled() {
        return this.skills == '';
    }

    handleOpenModal() {
        this.isConfirmModal = true;
    }

    handleClosedModal() {
        this.isConfirmModal = false;
    }

    connectedCallback() {
        this.handleSubscribe();
        // this.registerErrorListener();
        this.fetchScores();
    }

    handleSubscribe() {
        const messageCallback = (response) => {
            const leadId = response.data.payload.LeadId__c;
            const industryChanged = response.data.payload.Required_Industry_Changed__c;
            if (leadId === this.recordId && industryChanged === true) {
                this.handleRefreshScore();
            }
        };

        subscribe(this.channelName, -1, messageCallback).then(response => {
            this.subscription = response;
        });
    }

    fetchScores() {
        fetchLeadSkillScores({ leadId: this.recordId })
            .then(result => {
                if (result) {
                    this.generateSkillScore = false;
                    this.formatScores(result);
                } else {
                    this.generateSkillScore = true;
                }
            })
            .catch(error => {
                console.error('Error loading summary from Lead', error);
            });
    }

    handleGenerateScore() {
        this.generateSkillScore = false;
        this.handleRefreshScore();
    }

    async handleRefreshScore() {
        await this.loadSkillScores();
    }

    async loadSkillScores() {
        this.isConfirmModal = false;
        this.isLoading = true;
        try {
            const result = await getLeadSkillScores({ leadId: this.recordId });

            if (result) {
                this.formatScores(result);
            } else {
                console.warn('No Lead skill score found for this record');
            }

        } catch (e) {
            console.log('Error fetching data:', e?.body?.message || e);
        } finally {
            this.isLoading = false;
        }
    }

    formatScores(data) {
        let raw = data.replace(/```json/g, '')
            .replace(/```/g, '')
            .replace(/\u00A0/g, ' ')   // remove non-breaking spaces
            .replace(/[“”]/g, '"')     // replace fancy quotes with normal
            .trim();

        let parsed = raw;
        if (typeof raw === 'string') {
            try {
                parsed = JSON.parse(raw);
            } catch (e) {
                console.error('Failed to parse JSON:', e);
                return;
            }
        }
        try {
            // get all keys
            const keys = Object.keys(parsed);

            // find the dynamic industry key
            const industryKey = keys.find(k => k !== "role" && k !== "region");

            // get its value
            this.industryScore = parsed[industryKey] || 0;
            this.jsonRec.industryScore = this.industryScore;

            this.roleScore = parsed.role || 0;
            this.jsonRec.roleScore = this.roleScore;

            this.regionScore = parsed.region || 0;
            this.jsonRec.regionScore = this.regionScore;
            this.jsonRec.industryName = this.leadIndustry;
            this.getMatchingServiceResources();
        } catch (err) {
            console.error('Invalid Ai response json:', err);
            parsed = [];
        }
    }

    getMatchingServiceResources() {
        getMatchingServiceResources({ skillScoreJSON: JSON.stringify(this.jsonRec) })
            .then(result => {
                const matched = (result || [])
                    .filter(wrap => wrap.serviceResource)
                    .map(wrap => ({
                        ...wrap.serviceResource,
                        isSelected: false,
                        cssClass: 'user-item'
                    }));
                this.serviceResources = matched;
                this.availableUsers = [...this.serviceResources];
                this.skills = result?.length ? result[0].skills : '';
                this.filterUsers();
            })
            .catch(error => {
                this.showToast('Error', error?.message || error?.body?.message, 'error');
            });
    }

    async fetchServiceResources() {
        this.isLoadingUsers = true;
        try {
            const resources = await getActiveServiceResources();

            this.serviceResources = resources.map(resource => ({
                ...resource,
                isSelected: false,
                cssClass: 'user-item'
            }));

            this.filterUsers();
        } catch (e) {
            this.userError = e?.body?.message || e?.message || 'Failed to load users.';
        } finally {
            this.isLoadingUsers = false;
        }
    }

    filterUsers() {
        if (!this.searchTerm) {
            this.filteredUsers = [...this.serviceResources];
        } else {
            const searchLower = this.searchTerm.toLowerCase();
            this.filteredUsers = this.serviceResources.filter(user =>
                user.name.toLowerCase().includes(searchLower) ||
                (user.title && user.title.toLowerCase().includes(searchLower))
            );
        }
    }

    handleSearchChange(event) {
        this.searchTerm = event.target.value;
        this.filterUsers();
    }

    handleShowAllUsersChange(event) {
        this.showAllUsers = event.target.checked;
        //this.fetchServiceResources(); // Refetch with new limit
        if (!this.showAllUsers) {
            this.selectedUser = null;
            this.getMatchingServiceResources();
        } else {
            this.fetchServiceResources();
        }
    }

    handleUserSelection(event) {
        const userId = event.currentTarget.dataset.userId;
        const serviceResourceId = event.currentTarget.dataset.serviceResourceId;

        // Clear previous selection
        this.serviceResources.forEach(user => {
            user.isSelected = false;
            user.cssClass = 'user-item';
        });

        // Set new selection
        const selectedUser = this.serviceResources.find(user => user.userId === userId);
        if (selectedUser) {
            selectedUser.isSelected = true;
            selectedUser.cssClass = 'user-item user-item-selected';
            this.selectedUser = {
                userId: userId,
                serviceResourceId: serviceResourceId,
                name: selectedUser.name
            };
        }

        this.filterUsers(); // Refresh the filtered list
    }

    async handleAssignUser() {
        if (!this.selectedUser) return;
        this.showSpinner = true;

        try {
            const agentWorkId = await routeLeadToAgent({
                leadId: this.recordId,
                serviceResourceId: this.selectedUser.userId
            });

            this.dispatchEvent(new ShowToastEvent({
                title: 'Lead routed',
                message: agentWorkId ? `Agent Work Id: ${agentWorkId}` : 'Lead has been routed to the selected agent.',
                variant: 'success'
            }));
            this.showSpinner = false;
            this.isModalOpen = false;
        } catch (e) {
            this.showSpinner = false;
            this.dispatchEvent(new ShowToastEvent({
                title: 'Routing failed',
                message: e?.body?.message || e?.message || 'Unable to route the lead.',
                variant: 'error'
            }));
        } finally {
            this.showSpinner = false;
            this.selectedUser = null;
        }
    }

    handleAssignUserUsingOmni() {
        this.showSpinner = true;
        routeThroughOmni({
            leadId: this.recordId,
            skills: this.skills
        }).then(result => {
            this.showSpinner = false;
            this.showToast('Routing Success', 'This lead will route to any available agent with these skills', 'success');
            this.isModalOpen = false;
        }).catch(e => {
            this.showSpinner = false;
            this.showToast('Error', e?.body?.message || e?.message, 'error');
        })
    }

    get industryWidthStyle() {
        return `width: ${this.industryScore * 10}%`;
    }

    get roleWidthStyle() {
        return `width: ${this.roleScore * 10}%`;
    }

    get regionWidthStyle() {
        return `width: ${this.regionScore * 10}%`;
    }

    get industryBarClass() {
        return `score-progress ${this.getBarColorClass(this.industryScore)}`;
    }

    get roleBarClass() {
        return `score-progress ${this.getBarColorClass(this.roleScore)}`;
    }

    get regionBarClass() {
        return `score-progress ${this.getBarColorClass(this.regionScore)}`;
    }

    getBarColorClass(score) {
        if (score < 4) return 'bar-red';
        if (score >= 7) return 'bar-green';
        return 'bar-yellow';
    }

    get isAssignDisabled() {
        return !this.selectedUser;
    }

    handleAssignLead(event) {
        this.selectedUser = null;
        this.isModalOpen = true;
    }

    closeModal() {
        this.isModalOpen = false;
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