import Toybox.Activity;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Time;
import Toybox.Timer;
import Toybox.WatchUi;

// Strength and mobility player. Each set shows the planned reps and load:
//   UP/DOWN (or swipe) changes the field being edited (reps, or kg in 2.5 kg steps); MENU or a tap on the other row
//   switches field; START logs the set and starts the rest timer (START again skips rest).
//   Timed exercises: START runs the countdown and logs the set at zero.
// BACK opens Resume / Skip exercise / Finish / Discard.
class StrengthPlayer extends WatchUi.View {
    enum { WORK, TIMING, REST, DONE }
    enum { FIELD_REPS, FIELD_KG }

    private var _detail;
    private var _steps;
    private var _recorder;
    private var _timer = null;
    private var _laps = [];
    private var _idx = 0;
    private var _set = 1;
    private var _reps = 0;
    private var _kg = null;
    private var _field = FIELD_REPS;
    private var _phase = WORK;
    private var _left = 0;
    private var _h = 0;

    function initialize(detail) {
        View.initialize();
        _detail = detail;
        _steps = detail["steps"];
        _recorder = new Recorder(detail["sport"]);
        $.gRecorder = _recorder;
        startExercise();
    }

    function onShow() {
        _timer = new Timer.Timer();
        _timer.start(method(:tick), 1000, true);
    }

    function onHide() {
        if (_timer != null) {
            _timer.stop();
            _timer = null;
        }
    }

    private function step() {
        return _steps[_idx];
    }

    private function timed() {
        var m = step()["measure"];
        return "duration".equals(m) || (step()["reps"] == null && step()["sec"] != null);
    }

    private function weighted() {
        return "weight".equals(step()["measure"]) || step()["kg"] != null;
    }

    private function sets() {
        var s = step()["sets"];
        return s == null || s < 1 ? 1 : s;
    }

    private function startExercise() {
        if (_idx >= _steps.size()) {
            return;
        }
        var s = step();
        _reps = s["reps"] != null ? s["reps"] : (s["repsMax"] != null ? s["repsMax"] : 0);
        _kg = s["kg"] != null ? s["kg"].toFloat() : (weighted() ? 0.0 : null);
        _field = FIELD_REPS;
        resetTimer();
    }

    private function resetTimer() {
        _phase = WORK;
        if (_idx < _steps.size() && timed()) {
            var sec = step()["sec"];
            _left = sec == null ? 30 : sec;
        }
    }

    function tick() {
        if (_phase == REST || _phase == TIMING) {
            _left -= 1;
            if (_left <= 3 && _left > 0) {
                Layout.vibrate(false);
            }
            if (_left <= 0) {
                if (_phase == TIMING) {
                    logSet();
                } else {
                    Layout.vibrate(true);
                    resetTimer();
                }
            }
        }
        WatchUi.requestUpdate();
    }

    function adjust(delta) {
        if (_phase == REST) {
            _left = _left + delta * 15 > 0 ? _left + delta * 15 : 0;
        } else if (_phase == WORK && timed()) {
            _left = _left + delta * 5 > 5 ? _left + delta * 5 : 5;
        } else if (_phase == WORK) {
            if (_field == FIELD_KG && _kg != null) {
                _kg = _kg + delta * 2.5 > 0 ? _kg + delta * 2.5 : 0.0;
            } else {
                _reps = _reps + delta > 0 ? _reps + delta : 0;
            }
        }
        WatchUi.requestUpdate();
    }

    function toggleField() {
        if (_kg != null) {
            _field = _field == FIELD_REPS ? FIELD_KG : FIELD_REPS;
            WatchUi.requestUpdate();
        }
    }

    function primary() {
        if (_phase == REST) {
            resetTimer();
        } else if (_phase == TIMING) {
            logSet();
        } else if (_phase == WORK) {
            if (timed()) {
                _phase = TIMING;
            } else {
                logSet();
            }
        }
        WatchUi.requestUpdate();
    }

    // Tap the reps row or the kg row to edit it; tap elsewhere to log the set.
    function tap(y) {
        if (_phase == WORK && !timed() && _kg != null && _h > 0) {
            if ((y - _h * 0.42).abs() < _h * 0.09) {
                _field = FIELD_REPS;
                WatchUi.requestUpdate();
                return;
            }
            if ((y - _h * 0.6).abs() < _h * 0.08) {
                _field = FIELD_KG;
                WatchUi.requestUpdate();
                return;
            }
        }
        primary();
    }

    private function logSet() {
        var s = step();
        var lap = { "step" => _idx, "set" => _set };
        if (s["key"] != null) {
            lap["key"] = s["key"];
        }
        if (timed()) {
            var sec = s["sec"] == null ? 30 : s["sec"];
            lap["seconds"] = sec - (_left > 0 ? _left : 0);
            _recorder.lap(null, null);
        } else {
            lap["reps"] = _reps;
            if (_kg != null) {
                lap["loadKg"] = _kg;
            }
            _recorder.lap(_reps, _kg);
        }
        _laps.add(lap);
        Layout.vibrate(false);

        var rest = s["rest"];
        if (_set < sets()) {
            _set++;
            resetTimer();
        } else {
            _idx++;
            _set = 1;
            if (_idx >= _steps.size()) {
                finish();
                return;
            }
            startExercise();
        }
        if (rest != null && rest > 0) {
            _phase = REST;
            _left = rest;
        }
        WatchUi.requestUpdate();
    }

    function skipDrill() {
        _idx++;
        _set = 1;
        if (_idx >= _steps.size()) {
            finish();
            return;
        }
        startExercise();
        WatchUi.requestUpdate();
    }

    function finish() {
        _phase = DONE;
        onHide();
        var done = new SessionFinish(_detail, _recorder, _laps, _recorder.startedAt);
        var rpe = new RpeView(done);
        WatchUi.switchToView(rpe, new RpeDelegate(rpe), WatchUi.SLIDE_LEFT);
    }

    function discard() {
        onHide();
        _recorder.finish(false);
        $.gRecorder = null;
        WatchUi.popView(WatchUi.SLIDE_RIGHT);
    }

    function onUpdate(dc) {
        _h = dc.getHeight();
        Layout.clear(dc);
        if (_phase == DONE || _idx >= _steps.size()) {
            return;
        }
        var s = step();
        Layout.line(dc, 0.14, s["name"], [Graphics.FONT_SMALL, Graphics.FONT_TINY, Graphics.FONT_XTINY], Graphics.COLOR_WHITE);
        Layout.line(dc, 0.25, "Set " + _set.format("%d") + "/" + sets().format("%d") + "  |  " + (_idx + 1).format("%d") + "/" + _steps.size().format("%d"),
            [Graphics.FONT_XTINY], Layout.DIM);

        if (_phase == REST) {
            Layout.line(dc, 0.4, "REST", [Graphics.FONT_SMALL, Graphics.FONT_TINY], Layout.ACCENT);
            Layout.line(dc, 0.56, Layout.clock(_left), [Graphics.FONT_NUMBER_MEDIUM, Graphics.FONT_LARGE], Graphics.COLOR_WHITE);
            Layout.line(dc, 0.7, "START skip  |  UP/DOWN 15s", [Graphics.FONT_XTINY], Layout.DIM);
        } else if (timed()) {
            Layout.line(dc, 0.47, Layout.clock(_left), [Graphics.FONT_NUMBER_MEDIUM, Graphics.FONT_LARGE], _phase == TIMING ? Layout.ACCENT : Graphics.COLOR_WHITE);
            Layout.line(dc, 0.66, _phase == TIMING ? "START to log now" : "START to begin", [Graphics.FONT_XTINY], Layout.DIM);
        } else {
            var repsColor = _field == FIELD_REPS ? Layout.ACCENT : Graphics.COLOR_WHITE;
            Layout.line(dc, 0.42, _reps.format("%d") + " reps", [Graphics.FONT_LARGE, Graphics.FONT_MEDIUM, Graphics.FONT_SMALL], repsColor);
            if (_kg != null) {
                var kgColor = _field == FIELD_KG ? Layout.ACCENT : Graphics.COLOR_WHITE;
                Layout.line(dc, 0.6, Layout.kg(_kg) + " kg", [Graphics.FONT_MEDIUM, Graphics.FONT_SMALL], kgColor);
            }
            var hint = s["rir"] != null ? "Leave " + s["rir"].format("%d") + " in reserve" : "START to log set";
            Layout.line(dc, 0.73, hint, [Graphics.FONT_XTINY], Layout.DIM);
        }

        var footer = Layout.clock(Time.now().value() - _recorder.startedAt);
        var info = Activity.getActivityInfo();
        if (info != null && info.currentHeartRate != null) {
            footer = footer + "  |  " + info.currentHeartRate.format("%d") + " bpm";
        }
        Layout.line(dc, 0.85, footer, [Graphics.FONT_XTINY], Layout.DIM);
    }
}

class StrengthDelegate extends WatchUi.BehaviorDelegate {
    private var _p;

    function initialize(player) {
        BehaviorDelegate.initialize();
        _p = player;
    }

    function onPreviousPage() {
        _p.adjust(1);
        return true;
    }

    function onNextPage() {
        _p.adjust(-1);
        return true;
    }

    function onSelect() {
        _p.primary();
        return true;
    }

    function onTap(event) {
        _p.tap(event.getCoordinates()[1]);
        return true;
    }

    function onMenu() {
        _p.toggleField();
        return true;
    }

    function onBack() {
        PlayerMenu.open(_p, "Skip exercise");
        return true;
    }
}
