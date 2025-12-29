import { LightningElement, api, track } from 'lwc';
import saveTask from '@salesforce/apex/TaskController.saveTask';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { CloseActionScreenEvent } from 'lightning/actions';

export default class TimeSlotPicker extends LightningElement {
    // @api slotsByWeek = []; // 2D array from prompt
    @track weeks = [];
    @track schedule = [];
    @api recordId;
    @api isConfirmAvailability = false;
    @api isScheduleMeeting = false;

    @track selectedDate;
    @track activeTab;
    @track selectedTimes = [];
    dateTimeVal;
    selectedSubject = 'Follow-up availability';
    @api showTasks;
    taskRec = {
        subject: '',
        followUpTime: null,
        recordId: ''
    }
    selectedTimeValues = [];
    selectedTime;
    showDateTime;

    _slotsByWeek; // backing variable

    @api
    get slotsByWeek() {
        return this._slotsByWeek;
    }
    set slotsByWeek(value) {
        console.log('Raw received slotsByWeek:', value);

        // Parse if string
        let parsedValue = value;
        if (typeof value === 'string') {
            try {
                parsedValue = JSON.parse(value);
            } catch (e) {
                console.error('Failed to parse slotsByWeek JSON:', e);
                return;
            }
        }

        this._slotsByWeek = parsedValue;

        console.log('Parsed slotsByWeek:', parsedValue);
        if(parsedValue){
            const sch = this.transformResponse(parsedValue);

            if (sch && Array.isArray(sch)) {
                this.showDateTime = true;
                const now = new Date();
                const todayStr = now.toISOString().split('T')[0]; // e.g. "2025-09-03"
                const currentTime = now.toTimeString().slice(0, 8); // "HH:mm:ss"

                this.schedule = sch.map((week, idx) => {
                    const firstDateObj = week.dates.length > 0 ? week.dates[0] : null;
                    let firstDate = firstDateObj ? firstDateObj.date : null;
                    let firstTimes = firstDateObj ? firstDateObj.times : [];

                    // 🚨 If the date is today, remove past times
                    if (firstDate === todayStr) {
                        firstTimes = firstTimes.filter(t => t > currentTime);
                    }

                    console.log('idx', idx, '  ', firstDate);

                    if (idx === 0 && firstDate) {
                        this.selectedDate = firstDate;
                        console.log('this.selectedDate', this.selectedDate);
                        this.selectedTimes = firstTimes;
                    }

                    return {
                        week: week.week,
                        dates: week.dates.map(d => {
                            let times = d.times;

                            // 🚨 Filter times only for today
                            if (d.date === todayStr) {
                                times = times.filter(t => t > currentTime);
                            }

                            return { ...d, times };
                        }),
                        options: week.dates.map(d => ({
                            label: d.date,
                            value: d.date
                        })),
                        selectedDate: firstDate,
                        timesUI: (firstTimes || []).map(time => ({
                            time,
                            variant: 'neutral'
                        }))
                    };
                });
            }
    }

        // if (parsedValue && parsedValue.schedules) {
        //     this.schedule = parsedValue.schedules.map((week, idx) => {
        //         const firstDateObj = week.dates.length > 0 ? week.dates[0] : null;
        //         const firstDate = firstDateObj ? firstDateObj.date : null;
        //         const firstTimes = firstDateObj ? firstDateObj.times : [];

        //         console.log('idx', idx, '  ', firstDate);
        //         if (idx === 0 && firstDate) {
        //             this.selectedDate = firstDate;
        //             console.log('idx', this.selectedDate);
        //             this.selectedTimes = firstTimes;
        //         }

        //         return {
        //             week: week.week,
        //             dates: week.dates,
        //             options: week.dates.map(d => ({
        //                 label: d.date,
        //                 value: d.date
        //             })),
        //             selectedDate: firstDate,
        //             timesUI: (firstTimes || []).map(time => ({
        //                 time,
        //                 variant: 'neutral'
        //             }))
        //         };
        //     });
        // }
    }

    transformResponse(input) {
        const weekLabels = [
            "Current Week",
            "Next Week",
            "2nd Next Week",
            "3rd Next Week"
        ];

        function formatTime(t) {
            try{
                let [h, m] = t.split(":");
                h = parseInt(h, 10);
                const ampm = h >= 12 ? "PM" : "AM";
                h = h % 12 || 12;
                return `${h}:${m} ${ampm}`;
            }
            catch( e ){
                console.log('msg--', e.message);
            }

        }

        const today = new Date();

        // Start of current week (Monday)
        const startOfWeek = new Date(today);
        startOfWeek.setDate(today.getDate() - (today.getDay() === 0 ? 6 : today.getDay() - 1));
        startOfWeek.setHours(0, 0, 0, 0);

        // Build 4 week ranges
        const weekRanges = weekLabels.map((_, i) => {
            const start = new Date(startOfWeek);
            start.setDate(start.getDate() + i * 7);
            const end = new Date(start);
            end.setDate(end.getDate() + 6);
            return { start, end };
        });

        // Initialize buckets
        const scheduleBuckets = weekLabels.map(() => []);

        input.schedules.forEach(week => {
            week.forEach(day => {
                if (!day || !Array.isArray(day) || !day.length) return;

                const first = day[0];
                if (typeof first !== "string" || !first.includes("T")) return;

                const datePart = first.split("T")[0];
                const d = new Date(datePart);

                // Find which week range it falls into
                const weekIndex = weekRanges.findIndex(
                    r => d >= r.start && d <= r.end
                );

                if (weekIndex !== -1) {
                    let times = day
                        .filter(t => typeof t === "string" && t.includes("T"))
                        .map(t => {
                            const timePart = t.split("T")[1].replace("Z", "");
                            return formatTime(timePart.slice(0, 5));
                        });

                    // For today: remove past times
                    const isToday = d.toDateString() === today.toDateString();
                    if (isToday) {
                        times = times.filter(t => {
                            const [hourMin, ampm] = t.split(" ");
                            let [hour, min] = hourMin.split(":");
                            hour = parseInt(hour, 10);
                            min = parseInt(min, 10);
                            if (ampm === "PM" && hour !== 12) hour += 12;
                            if (ampm === "AM" && hour === 12) hour = 0;
                            const slotDate = new Date(d);
                            slotDate.setHours(hour, min, 0, 0);
                            return slotDate > today;
                        });
                    }

                    if (times.length) {
                        scheduleBuckets[weekIndex].push({ date: datePart, times });
                    }
                }
            });
        });

        // Only include non-empty weeks
        const schedule = scheduleBuckets
            .map((dates, i) => ({
                week: weekLabels[i],
                dates
            }))
            .filter(w => w.dates.length > 0);

        console.log("schedule", JSON.stringify(schedule));
        return schedule;
    }







    handleSubjectChange(event) {
        this.selectedSubject = event.detail.value;
        console.log('selectedSubject===', this.selectedSubject);
    }

    handleTimeChange(event) {
        this.dateTimeVal = event.target.value;
        console.log(event.target.value);
    }

    formatTime(t) {
        try{
            let [h, m] = t.split(":");
            h = parseInt(h, 10);
            const ampm = h >= 12 ? "PM" : "AM";
            h = h % 12 || 12;
            return `${h}:${m} ${ampm}`;
        }
        catch( e ){
            console.log('msg--', e.message);
        }

    }

    handleScheduleTimeChange(event){
        this.selectedTime = event.detail.value;
        console.log('selectedTime', this.selectedTime);
        let formattedTime = this.formatTime(this.selectedTime);
        this.dispatchEvent(new CustomEvent('slotselected', {
            detail: {
                date: this.selectedDate,
                time: formattedTime
                // dateTimes: dateTimeVals
            }
        }));
    }

    // Fired whenever tab changes
    handleTabChange(event) {
        this.activeTab = event.target.label;
        console.log('Switched to tab:', this.activeTab);
        // find the active week from schedule
        const activeWeek = this.schedule.find(week => week.week === this.activeTab);

        // reset selectedDate to first date in this week
        this.selectedDate = activeWeek?.dates?.[0]?.date || null;
        console.log('selectedDate', this.selectedDate);
        this.selectedTime = null;

        if (this.isConfirmAvailability) {
            this.recomputeButtonVariants();
        }
        else {
            this.schedule = this.schedule.map(week => {
                console.log('this.selectedDate', this.selectedDate, '  ', week.selectedDate);
                //if (week.selectedDate === this.selectedDate) {
                    return {
                        ...week,
                        timesUI: week.timesUI.map(t => ({
                            ...t,
                            variant: t.time === this.selectedTime ? 'brand' : 'neutral'
                        }))
                    };
                //}
                //return week;
            });
        }
        //this.selectedDate = null;
        //this.selectedTimes = [];
        //this.selectedTime = null;
        //this.timesUI = [];
        this.dateTimeVal = null;
        this.dispatchEvent(new CustomEvent('tabchange', { detail: {} }));
    }

    handleDateChange(event) {
        if (!this.isConfirmAvailability) {
            this.selectedTimeValues = [];
            this.selectedTime = null;
        }
        this.dateTimeVal = null;
        console.log('date-->', event.detail.value);
        this.selectedDate = event.detail.value;

        // find matching times
        // for (let week of this.schedule) {
        //     const dateObj = week.dates.find(d => d.date === this.selectedDate);
        //     if (dateObj) {
        //         this.selectedTimes = dateObj.times;
        //         this.recomputeButtonVariants();
        //         break;
        //     }
        // }
        this.schedule = this.schedule.map(week => {
            if (week.dates.some(d => d.date === this.selectedDate)) {
                const dateObj = week.dates.find(d => d.date === this.selectedDate);
                const times = dateObj ? dateObj.times : [];

                return {
                    ...week,
                    selectedDate: this.selectedDate,
                    timesUI: times.map(time => {
                        const isSelected = this.selectedTimeValues.some(
                            t => t.date === this.selectedDate && t.time === time
                        );
                        return { time, variant: isSelected ? 'brand' : 'neutral' };
                    })
                };
            }
            return week;
        });
    }

    combineDateAndTime(dateVal, timeVal) {
        if (!dateVal || !timeVal) return null;
        const dateTimeStr = `${dateVal} ${timeVal}`;

        const [datePart, timePart, meridian] = dateTimeStr.split(/[\s]+/); // ["2025-09-08", "10:00", "AM"]

        let [hour, minute] = timePart.split(":").map(Number);

        // Convert AM/PM
        if (meridian === "PM" && hour !== 12) hour += 12;
        if (meridian === "AM" && hour === 12) hour = 0;

        // Build ISO-like string without shifting
        const isoString = `${datePart}T${String(hour).padStart(2, "0")}:${String(minute).padStart(2, "0")}:00.000`;

        console.log(isoString);
        //const localDateTime = new Date(dateTimeStr);

        // Convert to UTC string
        this.dateTimeVal = isoString;//localDateTime.toISOString();
        //this.dateTimeVal = localDateTime.toUTCString();
        // Convert 12h time (AM/PM) to 24h
        // const [time, modifier] = timeVal.split(" ");
        // let [hours, minutes] = time.split(":").map(Number);

        // if (modifier === "PM" && hours < 12) hours += 12;
        // if (modifier === "AM" && hours === 12) hours = 0;

        // // Build exact datetime string (local, no conversion)
        // const localDateTime = new Date(`${dateVal}T${hours.toString().padStart(2, "0")}:${minutes.toString().padStart(2, "0")}:00`);

        // // Get local ISO with timezone offset
        // this.dateTimeVal = localDateTime.toISOString();

        console.log("Final datetime to Salesforce -->", this.dateTimeVal);
    }

    handleSelect(event) {
        this.selectedTime = event.target.dataset.time;
        const selectedDate = event.target.dataset.date;
        this.selectedDate = selectedDate;
        console.log('User selected time:', this.selectedTime);
        console.log('isConfirmAvailability:', this.isConfirmAvailability);
        if (this.isConfirmAvailability) {
            // Multiple selection mode
            const exists = this.selectedTimeValues.some(
                t => t.date === this.selectedDate && t.time === this.selectedTime
            );

            if (exists) {
                this.selectedTimeValues = this.selectedTimeValues.filter(
                    t => !(t.date === this.selectedDate && t.time === this.selectedTime)
                );
            } else {
                this.selectedTimeValues = [
                    ...this.selectedTimeValues,
                    { date: this.selectedDate, time: this.selectedTime }
                ];
            }
        } else {
            // Single selection mode
            this.selectedTimeValues = [{ date: this.selectedDate, time: this.selectedTime }];
            console.log('else this.selectedDate, selected time--', this.selectedDate, this.selectedTime);
        }
        this.combineDateAndTime(this.selectedDate, this.selectedTime);
        if (this.isConfirmAvailability) {
            this.recomputeButtonVariants();
        } else {
            // recompute for the right week only
            this.schedule = this.schedule.map(week => {
                console.log('this.selectedDate', this.selectedDate, '  ', week.selectedDate);
                if (week.selectedDate === this.selectedDate) {
                    return {
                        ...week,
                        timesUI: week.timesUI.map(t => ({
                            ...t,
                            variant: t.time === this.selectedTime ? 'brand' : 'neutral'
                        }))
                    };
                }
                return week;
            });
        }

        this.dispatchEvent(new CustomEvent('slotselected', {
            detail: {
                date: this.selectedDate,
                time: this.selectedTime
                // dateTimes: dateTimeVals
            }
        }));
    }

    timesUI = [];
    recomputeButtonVariants() {
        this.schedule = this.schedule.map(week => {
            if (week.dates.some(d => d.date === this.selectedDate)) {
                const dateObj = week.dates.find(d => d.date === this.selectedDate);
                const times = dateObj ? dateObj.times : [];

                return {
                    ...week,
                    selectedDate: this.selectedDate,
                    timesUI: times.map(time => {
                        const isSelected = this.selectedTimeValues.some(
                            t => t.date === this.selectedDate && t.time === time
                        );
                        return { time, variant: isSelected ? 'brand' : 'neutral' };
                    })
                };
            }
            return week;
        });

        console.log('timesUI:', JSON.stringify(this.timesUI));
    }


    handleCreateTask() {
        this.taskRec.recordId = this.recordId;
        this.taskRec.subject = this.selectedSubject;
        if (this.dateTimeVal) {
            const dt = new Date(this.dateTimeVal);
            this.taskRec.followUpTime = dt.toISOString();
        } else {
            this.showToast('Error', 'Please select any given time', 'error');
            return;
        }
        console.log(
            'taskRec--->', JSON.stringify(this.taskRec));
        saveTask({ wrapper: this.taskRec })
            .then(() => {
                this.dispatchEvent(new CustomEvent('tasksaved', {
                    detail: {}
                }));
            })
            .catch(error => {
                this.showToast('Error', error?.body?.message || error?.message, 'error');
            })

    }

    handleCancel() {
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