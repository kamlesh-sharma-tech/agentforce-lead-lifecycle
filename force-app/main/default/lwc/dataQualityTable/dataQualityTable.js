import { LightningElement, api, track } from "lwc";

export default class DataQualityTable extends LightningElement {
    @api recordData; // Receives recordData from Flow
    @track showModal = false;
    @track selectedField = "";

    handleFixTypo(event) {
        const fieldName = event.target.dataset.id;
        const field = this.recordData.find(item => item.fieldName === fieldName);

        if (field) {
            field.value = field.suggestion; // Replace with suggested value
            this.recordData = [...this.recordData]; // Refresh UI
        }
    }

    handleNextSteps(event) {
        this.selectedField = event.target.dataset.id;
        this.showModal = true;
    }

    handleFetchClient() {
        console.log("Fetching information from client for:", this.selectedField);
        this.showModal = false;
    }

    handleUpdateManually() {
        console.log("Updating manually for:", this.selectedField);
        this.showModal = false;
    }

    closeModal() {
        this.showModal = false;
    }
}