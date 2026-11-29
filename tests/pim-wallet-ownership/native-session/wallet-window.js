function reportWallet(window) {
    const name = String(window.resourceClass).toLowerCase();
    if ((name === "ksecretd" || name === "org.kde.ksecretd") &&
            !window.hidden && window.frameGeometry.width > 32) {
        callDBus("org.sparkyos.Pim66Prompt", "/org/sparkyos/Pim66Prompt",
                 "org.sparkyos.Pim66Prompt", "Mapped", String(Date.now()));
    }
}
workspace.windowAdded.connect(window => {
    reportWallet(window);
    window.frameGeometryChanged.connect(() => reportWallet(window));
});
