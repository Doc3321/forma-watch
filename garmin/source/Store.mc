import Toybox.Application;
import Toybox.Lang;
import Toybox.Time;

// Everything the app keeps on the watch. Each queued result is its own key ("r_<clientId>") so no single value grows
// past the storage limit; "queue" holds the client ids in send order.
(:background)
module Store {
    const MAX_QUEUE = 12;
    const MAX_CACHED_SESSIONS = 6;

    function token() {
        return Application.Storage.getValue("token");
    }

    function setToken(token, name) {
        safeSet("token", token);
        safeSet("deviceName", name);
    }

    function clearToken() {
        safeDelete("token");
    }

    function today() {
        return Application.Storage.getValue("today");
    }

    function todayAt() {
        var at = Application.Storage.getValue("todayAt");
        return at == null ? 0 : at;
    }

    function setToday(today) {
        safeSet("today", today);
        safeSet("todayAt", Time.now().value());
    }

    // Marks a session done in the cached list so the list is right before the next sync.
    function markDone(key) {
        var t = today();
        if (t instanceof Dictionary && t["sessions"] instanceof Array) {
            var sessions = t["sessions"];
            for (var i = 0; i < sessions.size(); i++) {
                if (key.equals(sessions[i]["key"])) {
                    sessions[i]["state"] = "done";
                }
            }
            safeSet("today", t);
        }
    }

    function session(key) {
        return Application.Storage.getValue("s_" + key);
    }

    function setSession(key, detail) {
        var keys = Application.Storage.getValue("sessionKeys");
        if (!(keys instanceof Array)) {
            keys = [];
        }
        if (keys.indexOf(key) < 0) {
            keys.add(key);
        }
        while (keys.size() > MAX_CACHED_SESSIONS) {
            safeDelete("s_" + keys[0]);
            keys = keys.slice(1, null);
        }
        safeSet("s_" + key, detail);
        safeSet("sessionKeys", keys);
    }

    function handoff(key) {
        return Application.Storage.getValue("h_" + key);
    }

    function setHandoff(key) {
        safeSet("h_" + key, Time.now().value());
    }

    function queue() {
        var q = Application.Storage.getValue("queue");
        return (q instanceof Array) ? q : [];
    }

    function result(id) {
        return Application.Storage.getValue("r_" + id);
    }

    function enqueue(result) {
        var id = result["clientId"];
        var q = queue();
        if (q.indexOf(id) >= 0) {
            return;
        }
        safeSet("r_" + id, result);
        q.add(id);
        while (q.size() > MAX_QUEUE) {
            safeDelete("r_" + q[0]);
            q = q.slice(1, null);
        }
        safeSet("queue", q);
    }

    function dequeue(id) {
        var q = queue();
        var keep = [];
        for (var i = 0; i < q.size(); i++) {
            if (!id.equals(q[i])) {
                keep.add(q[i]);
            }
        }
        safeDelete("r_" + id);
        safeSet("queue", keep);
    }

    function safeSet(key, value) {
        try {
            Application.Storage.setValue(key, value);
        } catch (e) {
        }
    }

    function safeDelete(key) {
        try {
            Application.Storage.deleteValue(key);
        } catch (e) {
        }
    }
}
