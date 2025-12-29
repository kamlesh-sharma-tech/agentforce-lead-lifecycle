import { LightningElement,api,track, wire } from 'lwc';
import getLeadScoreAveragesByConversionStatus from '@salesforce/apex/LeadScoreController.getLeadScoreAveragesByConversionStatus';

export default class LeadConversionAverageScore extends LightningElement {

    @track minScore = '';
    @track maxScore = '';
    scoreLabelText = '';
    @track tooltipX;
    @track tooltipY;
    @track minX;
    @track minY;
    @track maxX;
    @track maxY;
    @track showLeadScoreTooltipFlag = false;
    @track showMinTooltipFlag = false;
    @track showMaxTooltipFlag = false;

    @api
    set totalLeadScore(value) {
        this._totalLeadScore = value;
        this.refreshGauge();
    }

    get totalLeadScore() {
        return this._totalLeadScore;
    }

    refreshGauge() {
        const canvas = this.template.querySelector('canvas');
        if (canvas && this.minScore && this.maxScore) {
            const ctx = canvas.getContext('2d');
            this.drawGauge(ctx, canvas);
        }
    }

    connectedCallback() {
        getLeadScoreAveragesByConversionStatus()
            .then(result => {
                this.minScore = result.nonConvertedAvg;
                this.maxScore = result.convertedAvg;
                console.log('minScore->>>', this.minScore);
                console.log('maxScore->>>', this.maxScore);

                // Wait until canvas is rendered
                window.requestAnimationFrame(() => {
                    const canvas = this.template.querySelector('canvas');
                    if (canvas) {
                        const ctx = canvas.getContext('2d');
                        this.drawGauge(ctx, canvas);
                    }
                });
            })
            .catch(error => {
                console.error('Error fetching averages:', error);
            });
    }

    // Updated methods in your LeadConversionAverageScore class

drawGauge(ctx, canvas) {
    const score = this.totalLeadScore;
    const min = this.minScore;
    const max = this.maxScore;

    console.log('score->>>>',score);
    console.log('min->>>>',min);
    console.log('max->>>>',max);

    const width = canvas.width;
    const height = canvas.height;
    const centerX = width / 2;
    const centerY = height;
    const radius = width / 2 - 10;

    ctx.clearRect(0, 0, width, height);

    const grad = ctx.createLinearGradient(0, 0, width, 0);
    const clamp = v => Math.max(0, Math.min(1, v));

    const yellowStop1 = clamp((min - 10) / 100);
    const yellowStop2 = clamp((min + (max - min)) / 100);

    grad.addColorStop(0, 'red');
    grad.addColorStop(yellowStop1, 'yellow');
    grad.addColorStop(yellowStop2, 'yellow');
    grad.addColorStop(1, 'green');

    ctx.beginPath();
    ctx.arc(centerX, centerY, radius, Math.PI, 2 * Math.PI);
    ctx.strokeStyle = grad;
    ctx.lineWidth = 20;
    ctx.lineCap = 'round';
    ctx.stroke();

    const clampedScore = Math.max(0, Math.min(score, 100));
    const angle = Math.PI + Math.PI * (clampedScore / 100);
    const needleLength = radius;

    const needleX = centerX + needleLength * Math.cos(angle);
    const needleY = centerY + needleLength * Math.sin(angle);
    const needleWidth = 6;

    const perpAngle1 = angle + Math.PI / 2;
    const perpAngle2 = angle - Math.PI / 2;

    const baseDistance = 10;
    const baseX1 = centerX + baseDistance * Math.cos(perpAngle1);
    const baseY1 = centerY + baseDistance * Math.sin(perpAngle1);

    const baseX2 = centerX + baseDistance * Math.cos(perpAngle2);
    const baseY2 = centerY + baseDistance * Math.sin(perpAngle2);

    // Triangle needle path
    ctx.beginPath();
    ctx.moveTo(needleX, needleY); // Tip
    ctx.lineTo(baseX1, baseY1);   // Left base
    ctx.lineTo(baseX2, baseY2);   // Right base
    ctx.closePath();
    ctx.fillStyle = '#000';
    ctx.fill();

    ctx.beginPath();
    ctx.arc(centerX, centerY, 5, 0, 2 * Math.PI);
    ctx.fillStyle = '#000';
    ctx.fill();

    // Store exact needle tip position for score marker
    this.tooltipX = needleX;
    this.tooltipY = needleY;

    // Calculate positions for min and max markers on the arc
    const minAngle = Math.PI + Math.PI * (min / 100);
    this.minX = centerX + radius * Math.cos(minAngle);
    this.minY = centerY + radius * Math.sin(minAngle);

    const maxAngle = Math.PI + Math.PI * (max / 100);
    this.maxX = centerX + radius * Math.cos(maxAngle);
    this.maxY = centerY + radius * Math.sin(maxAngle);

    this.scoreLabelText = `Score: ${score} (Range: ${min} – ${max})`;
    const customEvent = new CustomEvent("avgscore", {
        detail: min
    });

    this.dispatchEvent(customEvent);
}

get tooltipStyle() {
    if (this.tooltipX && this.tooltipY) {
        // Center the score marker dot exactly on needle tip
        // Assuming score-mark-dot has width/height of around 20-30px
        const dotSize = 25; // Adjust this based on your actual dot size
        return `left: ${this.tooltipX - (dotSize/2)}px; top: ${this.tooltipY - (dotSize/2)}px;`;
    }
    return 'display: none;';
}

get minScoreStyle() {
    if (this.minX && this.minY) {
        const dotSize = 25;
        return `left: ${this.minX - (dotSize/2)}px; top: ${this.minY - (dotSize/2)}px;`;
    }
    return 'display: none;';
}

get maxScoreStyle() {
    if (this.maxX && this.maxY) {
        const dotSize = 25;
        return `left: ${this.maxX - (dotSize/2)}px; top: ${this.maxY - (dotSize/2)}px;`;
    }
    return 'display: none;';
}


    showMinTooltip() {
        this.showMinTooltipFlag = true;
    }
    hideMinTooltip() {
        this.showMinTooltipFlag = false;
    }
    showMaxTooltip() {
        this.showMaxTooltipFlag = true;
    }
    hideMaxTooltip() {
        this.showMaxTooltipFlag = false;
    }
    showLeadScoreToolTip(){
        this.showLeadScoreTooltipFlag = true;
    }
    hideLeadScoreToolTip(){
        this.showLeadScoreTooltipFlag = false;
    }

}