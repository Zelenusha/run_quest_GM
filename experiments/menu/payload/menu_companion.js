/* R0-MENU spike: adds a real switchable tab to the installed /newgame DOM.
 * It does not execute addon Lua or claim file candidates are registered classes.
 * This file is loaded by the explicit menu-state companion, never by a gamemode. */
(function () {
    "use strict";
    if (window.RQMenuSpike) return;
    var mounted = null;
    var state = {};
    var active = false;
    var directory = "models/props_junk/";

    function element(tag, text, parent) {
        var node = document.createElement(tag);
        if (text !== undefined) node.textContent = text;
        if (parent) parent.appendChild(node);
        return node;
    }
    function bridge(method, argument) {
        if (!window.rqMenuSpike || typeof window.rqMenuSpike[method] !== "function") {
            status("Menu bridge is unavailable.");
            return;
        }
        window.rqMenuSpike[method](argument);
    }
    function status(text) {
        if (mounted) mounted.status.textContent = text;
    }
    function field(parent, label, type, value) {
        var row = element("label", label + " ", parent);
        row.style.display = "block";
        row.style.margin = "10px 0";
        var input = element(type === "select" ? "select" : "input", undefined, row);
        if (type !== "select") input.type = type;
        input.style.minWidth = "240px";
        if (value !== undefined) input.value = value;
        return input;
    }
    function fill(select, values, selected, title) {
        select.textContent = "";
        values.forEach(function (value) {
            var option = element("option", title ? title(value) : value, select);
            option.value = title ? value.id : value;
        });
        if (selected !== undefined) select.value = selected;
    }
    function switchTab(value) {
        active = value;
        if (!mounted) return;
        mounted.maplist.style.display = value ? "none" : mounted.originalDisplay;
        mounted.panel.style.display = value ? "block" : "none";
        mounted.mapButton.disabled = !value;
        mounted.rqButton.disabled = value;
    }
    function unmount() {
        if (!mounted) return;
        mounted.maplist.style.display = mounted.originalDisplay;
        mounted.maplist.style.top = mounted.originalTop;
        mounted.bar.remove();
        mounted.panel.remove();
        mounted = null;
        active = false;
    }
    function mount(page, maplist) {
        var bar = element("div", undefined, page);
        bar.id = "rq-menu-spike-tabs";
        bar.style.cssText = "position:absolute;left:16px;right:256px;top:16px;height:34px;z-index:2;display:flex;gap:8px";
        var mapButton = element("button", "Map", bar);
        var rqButton = element("button", "Run Quest settings (research spike)", bar);
        var panel = element("div", undefined, page);
        panel.style.cssText = "position:absolute;left:16px;right:256px;top:56px;bottom:16px;overflow:auto;background:#fff;color:#222;border-radius:5px;padding:18px;box-sizing:border-box";
        element("h2", "Run Quest — before server creation", panel);
        element("p", "This isolated spike saves a versioned JSON preset. It is not yet connected to the gamemode's C1 settings.", panel);
        element("p", "Addon selection records the Workshop ID; it does not enable, download or mount addons.", panel);
        var addon = field(panel, "Workshop addon", "select");
        var hp = field(panel, "Monster HP (spike limits)", "number", 1500);
        hp.min = "1";
        hp.max = "1000000";
        hp.step = "1";
        var model = field(panel, "Delivery model", "text", "models/props_junk/gascan001a.mdl");
        var path = field(panel, "Model directory", "text", directory);
        var browse = element("button", "Browse directory", panel);
        browse.onclick = function () { bridge("browse", path.value); };
        var up = element("button", "Parent directory", panel);
        up.onclick = function () {
            var parts = directory.replace(/\/$/, "").split("/");
            if (parts.length > 1) parts.pop();
            bridge("browse", parts.join("/") + "/");
        };
        var folders = field(panel, "Subdirectory", "select");
        folders.onchange = function () {
            if (folders.value) bridge("browse", directory + folders.value + "/");
        };
        var models = field(panel, "Model files", "select");
        models.onchange = function () { if (models.value) model.value = models.value; };
        element("p", "The following lists contain names inferred from lua/weapons and lua/entities files. Dynamic registrations and spawnability are not known before server Lua runs.", panel);
        var weapon = field(panel, "Weapon file candidate", "select");
        var entity = field(panel, "Entity file candidate", "select");
        var save = element("button", "Save spike preset", panel);
        var refresh = element("button", "Refresh catalog", panel);
        var message = element("p", "Loading catalog…", panel);
        message.setAttribute("role", "status");
        mounted = {
            page: page, bar: bar, panel: panel, maplist: maplist,
            originalDisplay: maplist.style.display, originalTop: maplist.style.top,
            mapButton: mapButton, rqButton: rqButton,
            addon: addon, hp: hp, model: model, path: path,
            folders: folders, models: models, weapon: weapon, entity: entity, status: message
        };
        maplist.style.top = "56px";
        mapButton.onclick = function () { switchTab(false); };
        rqButton.onclick = function () { switchTab(true); bridge("catalog"); };
        save.onclick = function () {
            status("Saving…");
            bridge("save", JSON.stringify({
                addonId: addon.value,
                model: model.value,
                monsterHp: Number(hp.value),
                weaponCandidate: weapon.value,
                entityCandidate: entity.value
            }));
        };
        refresh.onclick = function () { bridge("catalog"); };
        switchTab(false);
        bridge("catalog");
    }
    function refresh() {
        var page = document.querySelector(".page[ng-controller='ControllerNewGame']");
        var maplist = page && page.querySelector(".maplist");
        var allowed = page && maplist && window.gScope && window.gScope.Gamemode === "run_quest";
        if (!allowed) { unmount(); return; }
        if (mounted && mounted.page !== page) unmount();
        if (!mounted) mount(page, maplist);
    }
    function receive(message) {
        if (!mounted) return;
        if (message.kind === "catalog") {
            state = message.value;
            var preset = state.preset || {};
            fill(mounted.addon, [{ id: "", title: "No Workshop association" }].concat(state.addons || []), preset.addonId || "", function (addon) {
                return addon.title + (addon.id ? " [" + addon.id + "]" : "") +
                    (addon.id && !addon.mounted ? " (not mounted)" : "");
            });
            fill(mounted.weapon, [""].concat(state.weaponCandidates || []), preset.weaponCandidate || "");
            fill(mounted.entity, [""].concat(state.entityCandidates || []), preset.entityCandidate || "");
            if (preset.model) mounted.model.value = preset.model;
            if (preset.monsterHp) mounted.hp.value = preset.monsterHp;
            status(state.notice);
        } else if (message.kind === "models") {
            directory = message.value.directory;
            mounted.path.value = directory;
            fill(mounted.folders, [""].concat(message.value.directories || []));
            fill(mounted.models, [""].concat(message.value.models || []));
        } else if (message.kind === "saved") {
            status("Saved and read back: " + message.value.path + ". Start game still uses the normal menu.");
        } else if (message.kind === "error") {
            status("Error: " + message.value);
        }
    }
    window.RQMenuSpike = { receive: receive, refresh: refresh };
    // Angular replaces ng-view on route changes. Polling also catches gamemode changes.
    window.setInterval(refresh, 300);
    refresh();
}());
