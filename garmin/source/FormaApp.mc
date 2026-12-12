import Toybox.Application;
import Toybox.Background;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.Time;
import Toybox.WatchUi;

// The recording in progress, so onStop can save it if the app is closed mid-session.
var gRecorder = null;

// FORMA for Garmin. Foreground: pairing, today's list, the players. Background (every 30 min): send queued results and
// refresh today's sessions for the glance. Glance: today's next session.
(:background)
class FormaApp extends Application.AppBase {

    function initialize() {
        AppBase.initialize();
    }

    function onStart(state) {
    }

    function onStop(state) {
        if ($.gRecorder != null) {
            $.gRecorder.finish(true);
            $.gRecorder = null;
        }
    }

    function getInitialView() {
        Math.srand(Time.now().value() + System.getTimer());
        registerBackground();
        if (Store.token() == null) {
            var pair = new PairView();
            return [pair, new PairDelegate(pair)];
        }
        Sender.flush();
        var today = new TodayView();
        return [today, new TodayDelegate(today)];
    }

    function getServiceDelegate() {
        return [new FormaService()];
    }

    (:glance)
    function getGlanceView() {
        return [new FormaGlance()];
    }

    // Data from FormaService. Runs in whichever process is up (app or glance), so it only touches Application.Storage.
    function onBackgroundData(data) {
        if (data instanceof Dictionary) {
            try {
                if (data["revoked"] == true) {
                    Application.Storage.deleteValue("token");
                }
                var today = data["today"];
                if (today != null) {
                    Application.Storage.setValue("today", today);
                    Application.Storage.setValue("todayAt", Time.now().value());
                }
                var sent = data["sent"];
                if (sent instanceof Array && sent.size() > 0) {
                    var queue = Application.Storage.getValue("queue");
                    if (queue instanceof Array) {
                        var keep = [];
                        for (var i = 0; i < queue.size(); i++) {
                            if (sent.indexOf(queue[i]) < 0) {
                                keep.add(queue[i]);
                            } else {
                                Application.Storage.deleteValue("r_" + queue[i]);
                            }
                        }
                        Application.Storage.setValue("queue", keep);
                    }
                }
            } catch (e) {
                // Storage can be read-only in some contexts; the next foreground sync repeats the work (uploads are idempotent).
            }
        }
        WatchUi.requestUpdate();
    }

    function registerBackground() {
        if (Toybox has :Background) {
            try {
                Background.registerForTemporalEvent(new Time.Duration(30 * 60));
            } catch (e) {
            }
        }
    }
}
