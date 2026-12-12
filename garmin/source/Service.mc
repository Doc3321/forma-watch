import Toybox.Application;
import Toybox.Background;
import Toybox.Lang;
import Toybox.System;

// Background round: send the oldest queued result (if any), then refresh today's list for the glance.
// Storage is read-only here, so results come back to the app in Background.exit and FormaApp.onBackgroundData applies them.
(:background)
class FormaService extends System.ServiceDelegate {
    private var _sending = null;
    private var _sent = [];

    function initialize() {
        ServiceDelegate.initialize();
    }

    function onTemporalEvent() {
        if (Application.Storage.getValue("token") == null) {
            Background.exit(null);
            return;
        }
        var queue = Application.Storage.getValue("queue");
        if (queue instanceof Array && queue.size() > 0) {
            var body = Application.Storage.getValue("r_" + queue[0]);
            if (body != null) {
                _sending = queue[0];
                Api.post("/api/watch/results", body, method(:onResult));
                return;
            }
        }
        Api.get("/api/watch/today", method(:onToday));
    }

    function onResult(code, data) {
        if (code == 401) {
            Background.exit({ "revoked" => true });
            return;
        }
        // 200 = stored (or a replay); 400/409 = this upload can never succeed, so it must not block the queue.
        if (code == 200 || code == 400 || code == 409) {
            _sent.add(_sending);
        }
        Api.get("/api/watch/today", method(:onToday));
    }

    function onToday(code, data) {
        var out = { "sent" => _sent };
        if (code == 200 && data instanceof Dictionary) {
            out["today"] = data;
        } else if (code == 401) {
            out["revoked"] = true;
        }
        try {
            Background.exit(out);
        } catch (e) {
            // Too big to hand over: keep just the receipts.
            Background.exit({ "sent" => _sent });
        }
    }
}
