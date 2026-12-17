// Adds the soundtrack stems in audio/ (made by make-audio.py) to the open launch film project.
// Safe to run again: it replaces the audio layers it added before. build.jsx runs it too.

(function () {
    var ROOT = new File($.fileName).parent.fsName + "/";
    var STEMS = ["music", "sfx-whoosh", "sfx-mouse", "sfx-interface", "sfx-formats", "sfx-accents"];
    var NAMES = {
        "music": "♪ Music", "sfx-whoosh": "♪ SFX – whooshes", "sfx-mouse": "♪ SFX – mouse clicks",
        "sfx-interface": "♪ SFX – interface", "sfx-formats": "♪ SFX – formats", "sfx-accents": "♪ SFX – accents"
    };

    var proj = app.project, main = null, folder = null, i, j;
    for (i = 1; i <= proj.numItems; i++) {
        var it = proj.item(i);
        if (it instanceof CompItem && it.name === "Swaprr — Launch Film") main = it;
        if (it instanceof FolderItem && it.name === "Audio") folder = it;
    }
    if (!main) throw new Error("Open Swaprr Launch Film.aep first");
    if (!folder) folder = proj.items.addFolder("Audio");

    for (i = 0; i < STEMS.length; i++) {
        var name = NAMES[STEMS[i]];
        for (j = main.numLayers; j >= 1; j--) if (main.layer(j).name === name) main.layer(j).remove();
        var file = new File(ROOT + "audio/" + STEMS[i] + ".wav");
        if (!file.exists) throw new Error("missing audio/" + STEMS[i] + ".wav");
        var item = null;
        for (j = 1; j <= folder.numItems; j++) {
            if (folder.item(j).file && folder.item(j).file.fsName === file.fsName) item = folder.item(j);
        }
        if (item) item.replace(file); else {
            item = proj.importFile(new ImportOptions(file));
            item.parentFolder = folder;
        }
        var l = main.layers.add(item);
        l.name = name;
        l.startTime = 0;
        l.moveToEnd();
    }
})();
