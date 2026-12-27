const dialog = document.getElementById('ios-dialog');
document.getElementById('ios-install').addEventListener('click', () => dialog.showModal());
document.getElementById('close-dialog').addEventListener('click', () => dialog.close());
dialog.addEventListener('click', (event) => {
  if (event.target === dialog) dialog.close();
});

fetch('./build-info.json').then((response) => response.ok ? response.json() : null)
  .then((build) => {
    if (!build?.source) return;
    const version = document.getElementById('build-version');
    version.textContent = 'Android build ' + build.source.slice(0, 7);
    version.hidden = false;
  }).catch(() => {});
