# RAO-AutoUpdater-Pruebas

Canal de actualización del **entorno de pruebas** de Rhember AO PvP (rama `dev`, servidor `23.175.40.125:7667`). Lo lee solo el launcher «Rhember AO Pruebas»; los jugadores usan `Sazked/RAO-AutoUpdater`, que este repo no toca.

- `manifest.json`: el cliente de pruebas publicado (lo escribe `scripts/Publish-PruebasClientRelease.ps1`). También lo lee el servidor de pruebas (`-client-version-manifest`) para exigir esa versión.
- `launcher-manifest.json`: el launcher de pruebas publicado (lo escribe `scripts/Publish-PruebasLauncherRelease.ps1`).
- `patch-notes.json`: las noticias del launcher de pruebas (mismo formato que el canal de los jugadores).

Los dos scripts se niegan a publicar en otro repositorio, desde una copia que no sea la de este repo, un cliente sin el `override.cfg` de pruebas o un launcher que no sea el de pruebas. Sin `-Publish` son una vista previa.

Pasos completos: `pruebas/README.md` del repo `Sazked/RAO-Launcher` (de donde salió esta carpeta).

No guardar tokens ni credenciales acá: el repo es público para que el launcher lo lea sin cuenta.
