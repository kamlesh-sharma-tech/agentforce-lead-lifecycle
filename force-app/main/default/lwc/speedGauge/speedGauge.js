import { LightningElement, api } from 'lwc';
import { loadScript } from 'lightning/platformResourceLoader';
import PLOTLY from '@salesforce/resourceUrl/PlotlyJS';

export default class SpeedGauge extends LightningElement {
  _plotlyLoaded = false;
  _renderedOnce = false;

  // Make these configurable from App Builder if you want
  @api value = 420;         // numeric gauge value
  @api reference = 400;     // delta reference
  @api max = 500;           // gauge max
  @api threshold = 490;     // threshold value
  @api title = 'Speed';     // title

  renderedCallback() {
    if (this._renderedOnce) return;
    this._renderedOnce = true;

    loadScript(this, PLOTLY)
      .then(() => {
        this._plotlyLoaded = true;
        this.drawGauge();
        // Handle responsive resizing
        window.addEventListener('resize', this._resizeHandler);
        window.addEventListener('plotlyLoaded', this.handlePlotlyLoaded);
      })
      .catch((e) => {
        // eslint-disable-next-line no-console
        console.error('Plotly failed to load body', e?.message, e?.body?.messgage);
        // console.error('Plotly failed to load', e?.messgage);
      });
  }

  handlePlotlyLoaded = (event) => {
        console.log('Plotly is ready:', event.detail.plotly);
        // You can now use Plotly here
        event.detail.plotly.newPlot(this.template.querySelector('.chart'));
    };

  disconnectedCallback() {
    window.removeEventListener('resize', this._resizeHandler);
    const el = this._el;
    if (el && window.Plotly?.purge) {
      window.Plotly.purge(el);
    }
  }

  get _el() {
    return this.template.querySelector('[data-id="gauge"]');
  }

  _resizeHandler = () => {
    if (this._el && window.Plotly?.Plots?.resize) {
      window.Plotly.Plots.resize(this._el);
    }
  };

  drawGauge() {
    if (!this._plotlyLoaded || !this._el) return;

    const data = [
      {
        type: 'indicator',
        mode: 'gauge+number+delta',
        value: Number(this.value) || 0,
        title: { text: this.title, font: { size: 24 } },
        delta: { reference: Number(this.reference) || 0, increasing: { color: 'RebeccaPurple' } },
        gauge: {
          axis: { range: [null, Number(this.max) || 100], tickwidth: 1, tickcolor: 'darkblue' },
          bar: { color: 'darkblue' },
          bgcolor: 'white',
          borderwidth: 2,
          bordercolor: 'gray',
          steps: [
            { range: [0, Math.min(250, this.max)], color: 'cyan' },
            { range: [Math.min(250, this.max), Math.min(400, this.max)], color: 'royalblue' }
          ],
          threshold: {
            line: { color: 'red', width: 4 },
            thickness: 0.75,
            value: Math.min(Number(this.threshold) || 0, Number(this.max) || 0)
          }
        }
      }
    ];

    const layout = {
      margin: { t: 25, r: 25, l: 25, b: 25 },
      paper_bgcolor: 'lavender',
      font: { color: 'darkblue', family: 'Arial' }
    };

    window.Plotly.newPlot(this._el, data, layout, { displayModeBar: false, responsive: true });
  }

  // If you plan to update value/reference dynamically at runtime:
  @api refreshGauge(newValue) {
    const val = Number(newValue);
    if (!this._el || !window.Plotly) return;
    window.Plotly.restyle(this._el, { value: [val] });
  }
}