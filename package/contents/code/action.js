// request is supplied by the local helper as JSON, never from a window title.
(function () {
    function reply(payload) {
        callDBus(request.reply, '/TCV', 'org.tcv.Panel1', 'Result', JSON.stringify(payload));
    }
    function fail(code) { reply({ok: false, error: code}); }
    function confirm(windows, target, done) {
        function arrived(w) {
            try { return w.output === target; } catch (_) { return false; }
        }
        let count = windows.filter(arrived).length;
        if (count === windows.length) return done(count);
        const timer = new QTimer();
        let checks = 0;
        timer.interval = 50;
        timer.timeout.connect(function () {
            try {
                count = windows.filter(arrived).length;
                if (count === windows.length || ++checks >= 16) {
                    timer.stop();
                    done(count);
                }
            } catch (_) {
                timer.stop();
                fail('err_request');
            }
        });
        timer.start();
    }
    try {
        const screens = Array.from(workspace.screens);
        const topology = JSON.stringify(screens.map(o => [o.name, o.geometry.x, o.geometry.y,
            o.geometry.width, o.geometry.height]).map(o => JSON.stringify(o)).sort());
        const targets = screens.filter(output => {
            const g = output.geometry;
            return [g.x, g.y, g.width, g.height].every((v, i) => v === request.rect[i]);
        });
        if (targets.length !== 1) return fail('err_screen');
        const target = targets[0];
        const candidates = Array.from(workspace.windowList()).filter(w =>
            w.normalWindow && w.moveableAcrossScreens && w.output && w.output !== target &&
            (w.desktops.length === 0 || Array.from(w.desktops).includes(workspace.currentDesktop)) &&
            (w.activities.length === 0 || Array.from(w.activities).includes(workspace.currentActivity)));
        function listing(extra) {
            return reply(Object.assign({ok: true, destination: target.name, topology: topology, windows: candidates.filter(w => w.output && w.output !== target).map(w => ({
                id: String(w.internalId), from: w.output.name, title: w.caption || ''
            }))}, extra));
        }
        if (request.batch) {
            const {from, to, ids} = request.batch;
            const sources = screens.filter(o => o.name === from && o !== target);
            if (sources.length !== 1 || target.name !== to || request.batch.topology !== topology)
                return fail('err_batch_changed');
            const group = candidates.filter(w => w.output === sources[0]);
            const actual = group.map(w => String(w.internalId));
            if (!ids.length || new Set(actual).size !== actual.length ||
                JSON.stringify(actual.sort()) !== JSON.stringify(Array.from(ids).sort()))
                return fail('err_batch_changed');
            const submitted = [];
            for (const w of group) {
                try {
                    if (w.output === sources[0]) workspace.sendClientToScreen(w, target);
                    submitted.push(w);
                } catch (_) { /* Report per-window failures without retrying or reversing moves. */ }
            }
            return confirm(submitted, target, moved => listing({moved: moved, failed: group.length - moved}));
        }
        if (!request.select) return listing({});
        const {id, from, to} = request.select;
        const chosen = candidates.filter(w => String(w.internalId) === id && w.output.name === from);
        if (target.name !== to || chosen.length !== 1) return fail('err_changed');
        const w = chosen[0];
        workspace.sendClientToScreen(w, target);
        return confirm([w], target, moved => {
            if (!moved) return fail('err_move');
            if (w.minimized) w.minimized = false;
            workspace.activeWindow = w;
            reply({ok: true, destination: target.name});
        });
    } catch (_) {
        fail('err_request');
    }
})();
