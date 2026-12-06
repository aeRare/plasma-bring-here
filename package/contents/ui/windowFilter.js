function normalizeSearch(text) {
    return text.toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, "");
}

function matchWindows(windows, query) {
    const search = normalizeSearch(query).trim();
    if (!search) return windows;
    const terms = search.split(/\s+/);
    return windows.filter(window => {
        const label = normalizeSearch(window.title + " " + window.from);
        return terms.every(term => label.includes(term));
    });
}
