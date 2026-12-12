import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.Time;
import Toybox.WatchUi;

// Builds a result for POST /api/watch/results. The client id is made once, when the session ends, and every retry
// sends the same body, so FORMA applies it exactly once however many times it arrives.
module Results {

    function newClientId() {
        var hex = "";
        for (var i = 0; i < 8; i++) {
            hex = hex + ((Math.rand() ^ (System.getTimer() << 3)) & 0xFFFF).format("%04x");
        }
        // RFC 4122 version 4 layout.
        return hex.substring(0, 8) + "-" + hex.substring(8, 12) + "-4" + hex.substring(13, 16) + "-a"
            + hex.substring(17, 20) + "-" + hex.substring(20, 32);
    }

    function build(key, sport, startedAt, endedAt, rpe, avgHr, maxHr, laps) {
        if (endedAt < startedAt) {
            endedAt = startedAt;
        }
        // FORMA accepts at most 8 hours per session.
        if (endedAt - startedAt > 8 * 3600) {
            startedAt = endedAt - 8 * 3600;
        }
        var body = {
            "clientId" => newClientId(),
            "sessionKey" => key,
            "sport" => sport,
            "startedAt" => startedAt,
            "endedAt" => endedAt,
            "laps" => laps
        };
        if (rpe != null) {
            body["rpe"] = rpe;
        }
        if (avgHr != null && avgHr > 0) {
            body["avgHr"] = avgHr;
        }
        if (maxHr != null && maxHr > 0) {
            body["maxHr"] = maxHr;
        }
        return body;
    }
}

// Sends queued results one at a time, oldest first. Failures stay queued; the next app start, the next finished session
// or the background round retries them.
module Sender {
    var busy = false;
    var lastCode = null;

    function flush() {
        if (busy || Store.token() == null) {
            return;
        }
        var q = Store.queue();
        if (q.size() == 0) {
            return;
        }
        var body = Store.result(q[0]);
        if (body == null) {
            Store.dequeue(q[0]);
            flush();
            return;
        }
        busy = true;
        new SendJob(q[0]).start(body);
    }

    function done(id, code) {
        busy = false;
        lastCode = code;
        if (code == 401) {
            Store.clearToken();
        } else if (code == 200 || code == 400 || code == 409) {
            // 200: stored (or a replay). 400/409: can never be accepted, so it must not block the queue.
            Store.dequeue(id);
            flush();
        }
        WatchUi.requestUpdate();
    }
}

class SendJob {
    private var _id;

    function initialize(id) {
        _id = id;
    }

    function start(body) {
        Api.post("/api/watch/results", body, method(:onDone));
    }

    function onDone(code, data) {
        Sender.done(_id, code);
    }
}
